# roboshop-terraform-v3

Multi-environment Terraform for RoboShop. No Terraform modules. The root `Makefile` is the reference file from `19-multi-env-code-structure` and is not modified.

Databases stay one EC2 instance each. Frontend and the other application components run in their own autoscaling groups. Each of those groups is registered with its own Application Load Balancer.

## Layout

| Component | Compute | Load balancer | Route53 |
|---|---|---|---|
| `mysql`, `mongodb`, `valkey`, `rabbitmq` | 1 EC2 instance | none | A record to the instance private IP |
| `frontend` | autoscaling group | public (internet-facing) | CNAME to the public load balancer DNS name |
| `catalogue`, `user`, `cart`, `shipping`, `payment`, `notification`, `orders`, `ratings` | one autoscaling group each | private (`internal = true`) | CNAME to that internal load balancer DNS name |

`internal` is set with `each.key != "frontend"`. That comparison is a boolean: `false` for frontend, so its load balancer is public, and `true` for every other application, so those load balancers are private.

A CNAME has to point at a hostname. The target is `aws_lb.applications[each.key].dns_name`. The frontend name resolves to public addresses. An internal load balancer name (`internal-....elb.amazonaws.com`) resolves to private addresses.

The autoscaling group registers its instances in that component's target group through `target_group_arns`. There is no separate target-group attachment.

## Components and ports

`databases` and `applications` in `env-dev/ec2.auto.tfvars` are the component lists. Terraform creates one resource set per key. Add or remove a key there to change the set. Each value includes `port`. An application value also includes `min_size`, `max_size`, and `desired_capacity`.

Listeners, target groups, and security groups use the port from that input. The dev file currently sets:

| Component | Port | Who can connect |
|---|---|---|
| `mysql` | 3306 | `0.0.0.0/0` on the instance |
| `mongodb` | 27017 | `0.0.0.0/0` on the instance |
| `valkey` | 6379 | `0.0.0.0/0` on the instance |
| `rabbitmq` | 5672 | `0.0.0.0/0` on the instance |
| `frontend` | 80 | internet to the load balancer, then the load balancer security group to the instances |
| `user` | 8001 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `catalogue` | 8002 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `cart` | 8003 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `shipping` | 8004 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `payment` | 8005 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `ratings` | 8006 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `orders` | 8007 | VPC CIDR to the load balancer, then the load balancer security group to the instances |
| `notification` | 8008 | VPC CIDR to the load balancer, then the load balancer security group to the instances |

SSH (22) stays open on every instance. Database Ansible still connects to the public IP from outside the VPC. Application instances also receive a public IP so user data can reach package mirrors and GitHub.

## Capacity

Group size is on the same `applications` entry as the port. The dev file sets min 1, max 5, and desired 1 for every component. Change one entry without changing the others.

`min_size` must be less than or equal to `desired_capacity`, and `desired_capacity` must be less than or equal to `max_size`.

A later `terraform apply` sets the group desired capacity back to this input. That can shrink a group that has scaled out.

## Scaling

Each application group has a step scaling policy. CloudWatch uses the group `CPUUtilization` average over two consecutive 5-minute periods.

- Above `cpu_scale_out_threshold` (50), the scale-out policy adds one instance. `cpu_scale_out_steps` is the step list. The default step starts at `lower_bound = 0` and has `scaling_adjustment = 1`, so any breach above 50 percent adds one instance. Add further steps with `upper_bound` when a hotter breach should add more than one.
- Below `cpu_scale_in_threshold` (20), the scale-in policy removes one instance. The group does not go below `min_size`.

New instances are warmed up for 300 seconds before another step adjustment counts them. The group replaces an instance only when the EC2 status check fails. The target group still uses its HTTP health check, on the component port and path `/health`, and treats only status 200 as healthy. That check decides which instances receive traffic. It does not have to pass before Terraform finishes creating the group.

## Bootstrap

Database Ansible stays a `null_resource`. It runs only after the database A records exist.

Application Ansible is user data on the launch template, `templates/application-user-data.sh.tftpl`. Each new instance installs Ansible and runs `ansible-pull` for its own `component_name`. The autoscaling group is created after database Ansible and after the application CNAME records, so those names exist before the first instances boot.

Replacing the launch template does not rerun user data on instances that are already running. Start an instance refresh, or change desired capacity, to pick up a new template.

## Apply order

1. Database instances, then their A records.
2. Database Ansible (`null_resource.databases`) only after those A records exist.
3. Application load balancers, target groups, and listeners.
4. Application CNAME records, after the listeners exist.
5. Launch templates and autoscaling groups. Groups wait until database Ansible has finished and the application CNAMEs exist. New instances run user data and register themselves with the component target group.
6. Step scaling policies and CPU alarms, after each autoscaling group exists.

## Plan and apply

`terraform init` uses the local backend. Pass both environment files explicitly. Nested `.auto.tfvars` files are not loaded automatically.

```bash
terraform init

terraform plan \
  -var-file="env-dev/ec2.auto.tfvars" \
  -var-file="env-dev/route53.auto.tfvars"

terraform apply \
  -var-file="env-dev/ec2.auto.tfvars" \
  -var-file="env-dev/route53.auto.tfvars"
```

## Makefile conflict

The copied Makefile still runs:

```make
terraform init -backend-config=env-$(env)/state.tfvars
terraform plan -var-file=env-$(env)/main.tfvars
```

This project does not include `env-dev/state.tfvars`, an S3 backend, or `env-dev/main.tfvars`. EC2 and Route53 inputs stay in separate files, so `make plan` cannot load them. `make apply` would copy `env-dev/*.auto.tfvars` into the root and Terraform would auto-load those copies, but only after `make init` succeeds. Use the commands above.

## Known conflicts

- Ansible roles call hosts such as `mysql.rdevopsb90.online`. These records are `mysql-dev.rdevopsb90.online`, as required. Catalogue, shipping, and the other service units will not resolve their backends until unsuffixed records exist in the same zone.
- Database provisioning uses the instance public IP. Database private IPs are used only for their Route53 A records. Terraform runs outside the VPC, so a private-IP SSH target is not reachable.
- `ami-0eec78ea4cbaaf5bd` is available in `us-east-1` only. That is the region in `env-dev/ec2.auto.tfvars`.
- Hosted zone `Z05126561EI2V4JVVXVBY` is not visible to IAM user `skalluru` in account `973714476881`. The only zone in this account is `learndevopsonline.com` (`Z01881573D6X7ZJV76YYR`). Apply will fail on the Route53 records until this account can change `rdevopsb90.online`.
