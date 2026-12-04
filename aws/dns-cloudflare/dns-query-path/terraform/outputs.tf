output "client_instance_id" {
  value       = aws_instance.client.id
  description = "Open a shell with: aws ssm start-session --target <id>"
}

output "vpc_resolver_ip" {
  value       = cidrhost(var.vpc_cidr, 2)
  description = "Expected Route 53 Resolver address inside the VPC (VPC+2)."
}
