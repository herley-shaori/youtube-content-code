output "name_servers" {
  value       = aws_route53_zone.delegated.name_servers
  description = "Route 53 name servers of the delegated zone. The same four are in the NS records in Cloudflare."
}

output "weighted_name" {
  value       = local.weighted_name
  description = "Answers with server 1 or server 2, split by weight."
}

output "failover_name" {
  value       = local.failover_name
  description = "Answers with server 1 while its health check passes, otherwise with server 2."
}

output "alias_url" {
  value       = "https://${local.alias_name}"
  description = "Alias record to the load balancer."
}

output "server_addresses" {
  value       = aws_eip.web[*].public_ip
  description = "Public addresses of server 1 and server 2."
}

output "primary_state" {
  value       = aws_ec2_instance_state.primary.state
  description = "running or stopped."
}
