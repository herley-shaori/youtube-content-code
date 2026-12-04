# A name in a Cloudflare zone pointed at an Application Load Balancer over HTTPS.
# The ALB answers with a fixed response, so there is no instance behind it: the lab is
# about DNS and the certificate, not about an application.
#
# One apply builds everything in order: the certificate request, its validation record in
# Cloudflare (always DNS only), the wait until ACM issues it, the HTTPS listener, and last
# the application record. Flip var.proxied to move between DNS only and proxied.

provider "aws" {
  profile             = var.aws_profile
  region              = var.aws_region
  allowed_account_ids = [var.account_id]

  dynamic "assume_role" {
    for_each = var.assume_role_name == null ? [] : [var.assume_role_name]
    content {
      role_arn     = "arn:aws:iam::${var.account_id}:role/${assume_role.value}"
      session_name = "terraform-cloudflare-to-alb"
    }
  }

  default_tags {
    tags = {
      "app-name"  = "cloudflare-to-alb"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

data "aws_availability_zones" "available" {
  state = "available"
}

data "cloudflare_zone" "main" {
  filter = { name = var.cloudflare_zone_name }
}

locals {
  # One name on the certificate, so exactly one validation record.
  validation = tolist(aws_acm_certificate.app.domain_validation_options)[0]
}

# ---- network: an internet-facing ALB needs two public subnets in two zones
resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "cloudflare-to-alb" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "cloudflare-to-alb" }
}

resource "aws_subnet" "public" {
  count             = 2
  vpc_id            = aws_vpc.lab.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone = data.aws_availability_zones.available.names[count.index]
  tags              = { Name = "cloudflare-to-alb-public-${count.index + 1}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "cloudflare-to-alb-public" }
}

resource "aws_route" "internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.lab.id
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# HTTPS from anywhere: the DNS only half of the lab has visitors reach the ALB directly.
# No egress rule: a fixed response never opens a connection to a target.
resource "aws_security_group" "alb" {
  name        = "cloudflare-to-alb"
  description = "DNS lab ALB: HTTPS in, nothing out"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "cloudflare-to-alb" }
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.alb.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
  description       = "HTTPS from the internet"
}

resource "aws_lb" "app" {
  name                       = "cloudflare-to-alb"
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = aws_subnet.public[*].id
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
  depends_on                 = [aws_route.internet]
}

# ---- certificate: issued by ACM, proven with a CNAME in the Cloudflare zone
resource "aws_acm_certificate" "app" {
  domain_name       = var.hostname
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# ACM has to read this CNAME as written, so it is never proxied. ACM returns names with a
# trailing dot; Cloudflare stores them without one.
resource "cloudflare_dns_record" "validation" {
  zone_id = data.cloudflare_zone.main.zone_id
  name    = trimsuffix(local.validation.resource_record_name, ".")
  type    = local.validation.resource_record_type
  content = trimsuffix(local.validation.resource_record_value, ".")
  ttl     = 60
  proxied = false
  comment = "ACM validation for the cloudflare-to-alb lab, managed by Terraform"
}

resource "aws_acm_certificate_validation" "app" {
  certificate_arn = aws_acm_certificate.app.arn
  depends_on      = [cloudflare_dns_record.validation]
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.app.certificate_arn

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Hello from the ALB\n"
      status_code  = "200"
    }
  }
}

# ---- the record the lab is about
resource "cloudflare_dns_record" "app" {
  zone_id = data.cloudflare_zone.main.zone_id
  name    = var.hostname
  type    = "CNAME"
  content = aws_lb.app.dns_name
  ttl     = 1 # automatic
  proxied = var.proxied
  comment = "cloudflare-to-alb lab: points at the lab ALB, managed by Terraform"

  depends_on = [aws_lb_listener.https]
}
