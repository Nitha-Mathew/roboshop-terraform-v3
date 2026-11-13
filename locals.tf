locals {
  common_tags = {
    project = "roboshop"
    env     = var.environment
  }

  default_subnet_ids = sort(data.aws_subnets.default.ids)
}
