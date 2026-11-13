locals {
  common_tags = {
    project = "roboshop"
    env     = var.environment
  }

  default_subnet_ids = sort(data.aws_subnets.default.ids)
}

check "instance_type_subnets" {
  assert {
    condition     = length(local.default_subnet_ids) >= 2
    error_message = "${var.instance_type} must be offered in at least two default-subnet availability zones so the load balancers can span two zones."
  }
}
