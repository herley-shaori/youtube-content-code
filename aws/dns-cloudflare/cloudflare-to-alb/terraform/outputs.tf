output "url" {
  value       = "https://${var.hostname}"
  description = "Open this in a browser, or check it with curl -I."
}

output "alb_dns_name" {
  value       = aws_lb.app.dns_name
  description = "Target of the CNAME. Visible from outside only while the record is DNS only."
}

output "proxy_status" {
  value       = var.proxied ? "proxied" : "DNS only"
  description = "Current proxy status of the application record."
}
