resource "aws_launch_template" "applications" {
  for_each = var.applications

  name_prefix   = "${each.key}-${var.environment}-"
  image_id      = var.ami_id
  instance_type = var.instance_type
  user_data = base64encode(templatefile("${path.module}/templates/application-user-data.sh.tftpl", {
    ansible_user     = var.ansible_user
    ansible_password = var.ansible_password
    component_name   = each.key
  }))

  network_interfaces {
    associate_public_ip_address = true
    delete_on_termination       = true
    device_index                = 0
    security_groups             = [aws_security_group.roboshop[each.key].id]
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name      = "${each.key}-${var.environment}"
      component = each.key
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name      = "${each.key}-${var.environment}"
      component = each.key
    })
  }

  tags = merge(local.common_tags, {
    Name      = "${each.key}-${var.environment}"
    component = each.key
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "applications" {
  for_each = var.applications

  name                      = "${each.key}-${var.environment}"
  min_size                  = each.value.min_size
  max_size                  = each.value.max_size
  desired_capacity          = each.value.desired_capacity
  vpc_zone_identifier       = local.default_subnet_ids
  health_check_type         = "EC2"
  health_check_grace_period = 300
  target_group_arns         = [aws_lb_target_group.applications[each.key].arn]

  launch_template {
    id      = aws_launch_template.applications[each.key].id
    version = tostring(aws_launch_template.applications[each.key].latest_version)
  }

  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name      = "${each.key}-${var.environment}"
      component = each.key
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  depends_on = [
    null_resource.databases,
    aws_route53_record.applications,
    aws_lb_listener.applications,
  ]
}

resource "aws_autoscaling_policy" "scale_out" {
  for_each = var.applications

  name                      = "${each.key}-${var.environment}-cpu-scale-out"
  autoscaling_group_name    = aws_autoscaling_group.applications[each.key].name
  policy_type               = "StepScaling"
  adjustment_type           = "ChangeInCapacity"
  metric_aggregation_type   = "Average"
  estimated_instance_warmup = 300

  dynamic "step_adjustment" {
    for_each = {
      for index, step in var.cpu_scale_out_steps : index => step
      if step.upper_bound != null
    }

    content {
      metric_interval_lower_bound = step_adjustment.value.lower_bound
      metric_interval_upper_bound = step_adjustment.value.upper_bound
      scaling_adjustment          = step_adjustment.value.scaling_adjustment
    }
  }

  dynamic "step_adjustment" {
    for_each = {
      for index, step in var.cpu_scale_out_steps : index => step
      if step.upper_bound == null
    }

    content {
      metric_interval_lower_bound = step_adjustment.value.lower_bound
      scaling_adjustment          = step_adjustment.value.scaling_adjustment
    }
  }
}

resource "aws_autoscaling_policy" "scale_in" {
  for_each = var.applications

  name                      = "${each.key}-${var.environment}-cpu-scale-in"
  autoscaling_group_name    = aws_autoscaling_group.applications[each.key].name
  policy_type               = "StepScaling"
  adjustment_type           = "ChangeInCapacity"
  metric_aggregation_type   = "Average"
  estimated_instance_warmup = 300

  step_adjustment {
    metric_interval_upper_bound = 0
    scaling_adjustment          = -1
  }
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  for_each = var.applications

  alarm_name          = "${each.key}-${var.environment}-cpu-high"
  alarm_description   = "Add instances to ${each.key} when average CPU stays above ${var.cpu_scale_out_threshold} percent."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_scale_out_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_autoscaling_policy.scale_out[each.key].arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.applications[each.key].name
  }

  tags = merge(local.common_tags, {
    Name      = "${each.key}-${var.environment}-cpu-high"
    component = each.key
  })
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  for_each = var.applications

  alarm_name          = "${each.key}-${var.environment}-cpu-low"
  alarm_description   = "Remove one instance from ${each.key} when average CPU stays below ${var.cpu_scale_in_threshold} percent."
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_scale_in_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_autoscaling_policy.scale_in[each.key].arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.applications[each.key].name
  }

  tags = merge(local.common_tags, {
    Name      = "${each.key}-${var.environment}-cpu-low"
    component = each.key
  })
}
