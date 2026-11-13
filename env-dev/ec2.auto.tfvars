aws_region       = "us-east-1"
environment      = "dev"
ami_id           = "ami-0eec78ea4cbaaf5bd"
instance_type    = "t3.small"
ansible_password = "DevOps321"
ansible_user     = "ec2-user"

cpu_scale_out_threshold = 50
cpu_scale_in_threshold  = 20

databases = {
  mysql    = { port = 3306 }
  mongodb  = { port = 27017 }
  valkey   = { port = 6379 }
  rabbitmq = { port = 5672 }
}

applications = {
  frontend     = { port = 80, min_size = 1, max_size = 5, desired_capacity = 1 }
  catalogue    = { port = 8002, min_size = 1, max_size = 5, desired_capacity = 1 }
  user         = { port = 8001, min_size = 1, max_size = 5, desired_capacity = 1 }
  cart         = { port = 8003, min_size = 1, max_size = 5, desired_capacity = 1 }
  shipping     = { port = 8004, min_size = 1, max_size = 5, desired_capacity = 1 }
  payment      = { port = 8005, min_size = 1, max_size = 5, desired_capacity = 1 }
  notification = { port = 8008, min_size = 1, max_size = 5, desired_capacity = 1 }
  orders       = { port = 8007, min_size = 1, max_size = 5, desired_capacity = 1 }
  ratings      = { port = 8006, min_size = 1, max_size = 5, desired_capacity = 1 }
}


