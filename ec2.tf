resource "aws_instance" "databases" {
  for_each = var.databases

  ami                         = var.ami_id
  instance_type               = var.instance_type
  vpc_security_group_ids      = [aws_security_group.roboshop[each.key].id]
  associate_public_ip_address = true

  tags = merge(local.common_tags, {
    Name      = "${each.key}-${var.environment}"
    component = each.key
  })
}
