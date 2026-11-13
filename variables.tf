variable "aws_region" {
  description = "AWS region. ami-0eec78ea4cbaaf5bd exists in us-east-1."
  type        = string
}

variable "environment" {
  description = "Deployment environment name used in tags and DNS."
  type        = string
}

variable "ami_id" {
  description = "Fixed RHEL 10 AMI ID. Do not replace this with a data source lookup."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for every RoboShop component."
  type        = string
}

variable "domain_name" {
  description = "Route53 domain name. The hosted zone must already exist."
  type        = string
}

variable "hosted_zone_id" {
  description = "Existing Route53 hosted zone ID. Terraform does not create this zone."
  type        = string
}

variable "ansible_password" {
  description = "SSH and Ansible password"
  type        = string
}

variable "ansible_user" {
  description = "SSH and Ansible user"
  type        = string
}

variable "databases" {
  description = "Database components and the port each instance accepts. These stay single EC2 instances."
  type = map(object({
    port = number
  }))

  validation {
    condition     = alltrue([for name, database in var.databases : database.port > 0 && database.port <= 65535])
    error_message = "Each database port must be from 1 to 65535."
  }
}

variable "applications" {
  description = "Frontend and application components. Each entry sets the listener port and the autoscaling group sizes."
  type = map(object({
    port             = number
    min_size         = number
    max_size         = number
    desired_capacity = number
  }))

  validation {
    condition = alltrue([
      for name, application in var.applications :
      application.port > 0 && application.port <= 65535 &&
      application.min_size <= application.desired_capacity &&
      application.desired_capacity <= application.max_size
    ])
    error_message = "Each application needs a port from 1 to 65535, and min_size <= desired_capacity <= max_size."
  }
}

variable "cpu_scale_out_threshold" {
  description = "Average CPU percent that triggers step scale-out on every application autoscaling group."
  type        = number
  default     = 50

  validation {
    condition     = var.cpu_scale_out_threshold > 0 && var.cpu_scale_out_threshold < 100
    error_message = "cpu_scale_out_threshold must be between 1 and 99."
  }
}

variable "cpu_scale_out_steps" {
  description = "Step adjustments measured from cpu_scale_out_threshold. lower_bound 0 with scaling_adjustment 1 adds one instance for any average above the threshold. Set upper_bound only when another step follows."
  type = list(object({
    lower_bound        = number
    upper_bound        = optional(number)
    scaling_adjustment = number
  }))
  default = [
    {
      lower_bound        = 0
      scaling_adjustment = 1
    },
  ]

  validation {
    condition = (
      length(var.cpu_scale_out_steps) > 0 &&
      var.cpu_scale_out_steps[0].lower_bound == 0 &&
      alltrue([for step in var.cpu_scale_out_steps : step.scaling_adjustment != 0])
    )
    error_message = "cpu_scale_out_steps must start at lower_bound 0, and every step must change capacity."
  }
}

variable "cpu_scale_in_threshold" {
  description = "Average CPU percent below which each application autoscaling group removes one instance."
  type        = number
  default     = 20

  validation {
    condition     = var.cpu_scale_in_threshold > 0 && var.cpu_scale_in_threshold < var.cpu_scale_out_threshold
    error_message = "cpu_scale_in_threshold must be greater than 0 and lower than cpu_scale_out_threshold."
  }
}


