output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "internet_gateway_id" {
  description = "ID of the internet gateway."
  value       = aws_internet_gateway.this.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets, ordered by availability zone name."
  value       = [for zone in sort(keys(aws_subnet.public)) : aws_subnet.public[zone].id]
}

output "private_subnet_ids" {
  description = "IDs of the private subnets, ordered by availability zone name."
  value       = [for zone in sort(keys(aws_subnet.private)) : aws_subnet.private[zone].id]
}

output "public_subnet_ids_by_zone" {
  description = "Map of availability zone name to public subnet ID."
  value       = { for zone, subnet in aws_subnet.public : zone => subnet.id }
}

output "private_subnet_ids_by_zone" {
  description = "Map of availability zone name to private subnet ID."
  value       = { for zone, subnet in aws_subnet.private : zone => subnet.id }
}

output "nat_gateway_ids" {
  description = "IDs of the NAT gateways, ordered by availability zone name."
  value       = [for zone in sort(keys(aws_nat_gateway.this)) : aws_nat_gateway.this[zone].id]
}

output "alb_security_group_id" {
  description = "ID of the security group for the application load balancer."
  value       = aws_security_group.alb.id
}

output "ecs_tasks_security_group_id" {
  description = "ID of the security group for the ECS tasks."
  value       = aws_security_group.ecs_tasks.id
}
