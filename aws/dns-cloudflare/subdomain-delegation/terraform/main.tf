# One subdomain of a Cloudflare zone delegated to Route 53, then used for three things
# a plain record cannot do: a weighted name, a failover name with a health check, and an
# alias to a load balancer.
#
# The parent zone stays in Cloudflare. The only thing added there is a set of NS records
# for the subdomain, one per Route 53 name server. Everything under the subdomain is then
# answered by Route 53.

provider "aws" {
  profile             = var.aws_profile
  region              = var.aws_region
  allowed_account_ids = [var.account_id]

  dynamic "assume_role" {
    for_each = var.assume_role_name == null ? [] : [var.assume_role_name]
    content {
      role_arn     = "arn:aws:iam::${var.account_id}:role/${assume_role.value}"
      session_name = "terraform-subdomain-delegation"
    }
  }

  default_tags {
    tags = {
      "app-name"  = "subdomain-delegation"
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

data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

data "cloudflare_zone" "main" {
  filter = { name = var.cloudflare_zone_name }
}

locals {
  weighted_name = "${var.weighted_label}.${var.delegated_zone}"
  failover_name = "${var.failover_label}.${var.delegated_zone}"
  alias_name    = "${var.alias_label}.${var.delegated_zone}"

  # One name on the certificate, so exactly one validation record.
  validation = tolist(aws_acm_certificate.alias.domain_validation_options)[0]
}

# ---- the delegation: a hosted zone in Route 53, and NS records for it in Cloudflare
resource "aws_route53_zone" "delegated" {
  name          = var.delegated_zone
  comment       = "subdomain-delegation lab: delegated from Cloudflare, managed by Terraform"
  force_destroy = true
}

# Route 53 assigns four name servers to every hosted zone. The parent zone has to list
# all four, exactly as they appear in the NS record inside the hosted zone.
resource "cloudflare_dns_record" "delegation" {
  count   = 4
  zone_id = data.cloudflare_zone.main.zone_id
  name    = var.delegated_zone
  type    = "NS"
  content = aws_route53_zone.delegated.name_servers[count.index]
  ttl     = 300
  comment = "subdomain-delegation lab: hands the subdomain to Route 53, managed by Terraform"
}

# ---- network: two public subnets in two zones (an internet-facing ALB needs both)
resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "subdomain-delegation" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "subdomain-delegation" }
}

resource "aws_subnet" "public" {
  count             = 2
  vpc_id            = aws_vpc.lab.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone = data.aws_availability_zones.available.names[count.index]
  tags              = { Name = "subdomain-delegation-public-${count.index + 1}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "subdomain-delegation-public" }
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

# ---- two small web servers, each with a fixed public address
# HTTP from anywhere: the Route 53 health checkers and the person running curl both come
# from the internet. No egress rule: the servers install nothing and call nothing.
resource "aws_security_group" "web" {
  name        = "subdomain-delegation-web"
  description = "DNS lab web servers: HTTP in, nothing out"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "subdomain-delegation-web" }
}

resource "aws_vpc_security_group_ingress_rule" "web_http" {
  security_group_id = aws_security_group.web.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
  description       = "HTTP from the internet and from Route 53 health checkers"
}

resource "aws_instance" "web" {
  count                  = 2
  ami                    = data.aws_ssm_parameter.al2023_arm64.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public[count.index].id
  vpc_security_group_ids = [aws_security_group.web.id]

  # The page says which server answered. The web server is the Python that ships with the
  # AMI, run as a service so it comes back after a stop and start.
  user_data = <<-EOT
    #!/bin/bash
    mkdir -p /var/www
    echo "Hello from server ${count.index + 1}" > /var/www/index.html
    cat > /etc/systemd/system/web.service <<UNIT
    [Unit]
    Description=Lab web server
    After=network-online.target

    [Service]
    ExecStart=/usr/bin/python3 -m http.server 80 --directory /var/www
    Restart=always

    [Install]
    WantedBy=multi-user.target
    UNIT
    systemctl enable --now web.service
  EOT

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "subdomain-delegation-web-${count.index + 1}" }

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_route.internet]
}

# An Elastic IP stays the same across a stop and start, so the records never change.
resource "aws_eip" "web" {
  count    = 2
  domain   = "vpc"
  instance = aws_instance.web[count.index].id
  tags     = { Name = "subdomain-delegation-web-${count.index + 1}" }
}

# The failover trigger: stopping server 1 is a Terraform change, not a console click.
resource "aws_ec2_instance_state" "primary" {
  instance_id = aws_instance.web[0].id
  state       = var.primary_running ? "running" : "stopped"
}

# ---- weighted: one name, two records, answers split by weight
resource "aws_route53_record" "weighted" {
  count          = 2
  zone_id        = aws_route53_zone.delegated.zone_id
  name           = local.weighted_name
  type           = "A"
  ttl            = 60
  set_identifier = "server-${count.index + 1}"
  records        = [aws_eip.web[count.index].public_ip]

  weighted_routing_policy {
    weight = var.weights[count.index]
  }
}

# ---- failover: the primary answers while its health check passes, else the secondary
resource "aws_route53_health_check" "primary" {
  type              = "HTTP"
  ip_address        = aws_eip.web[0].public_ip
  port              = 80
  resource_path     = "/"
  request_interval  = 30
  failure_threshold = 3
  tags              = { Name = "subdomain-delegation-primary" }
}

resource "aws_route53_record" "failover_primary" {
  zone_id         = aws_route53_zone.delegated.zone_id
  name            = local.failover_name
  type            = "A"
  ttl             = 60
  set_identifier  = "primary"
  records         = [aws_eip.web[0].public_ip]
  health_check_id = aws_route53_health_check.primary.id

  failover_routing_policy {
    type = "PRIMARY"
  }
}

resource "aws_route53_record" "failover_secondary" {
  zone_id        = aws_route53_zone.delegated.zone_id
  name           = local.failover_name
  type           = "A"
  ttl            = 60
  set_identifier = "secondary"
  records        = [aws_eip.web[1].public_ip]

  failover_routing_policy {
    type = "SECONDARY"
  }
}

# ---- alias: a name in the delegated zone that follows a load balancer
resource "aws_security_group" "alb" {
  name        = "subdomain-delegation-alb"
  description = "DNS lab ALB: HTTPS in, nothing out"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "subdomain-delegation-alb" }
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
  description       = "HTTPS from the internet"
}

resource "aws_lb" "app" {
  name                       = "subdomain-delegation"
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = aws_subnet.public[*].id
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
  depends_on                 = [aws_route.internet]
}

# The name now lives in Route 53, so the record that proves ownership to ACM is created
# in the hosted zone, not in Cloudflare. ACM can only find it once the delegation exists.
resource "aws_acm_certificate" "alias" {
  domain_name       = local.alias_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "validation" {
  zone_id = aws_route53_zone.delegated.zone_id
  name    = local.validation.resource_record_name
  type    = local.validation.resource_record_type
  ttl     = 60
  records = [local.validation.resource_record_value]
}

resource "aws_acm_certificate_validation" "alias" {
  certificate_arn         = aws_acm_certificate.alias.arn
  validation_record_fqdns = [aws_route53_record.validation.fqdn]
  depends_on              = [cloudflare_dns_record.delegation]
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.alias.certificate_arn

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Hello from the ALB\n"
      status_code  = "200"
    }
  }
}

resource "aws_route53_record" "alias" {
  zone_id = aws_route53_zone.delegated.zone_id
  name    = local.alias_name
  type    = "A"

  alias {
    name                   = aws_lb.app.dns_name
    zone_id                = aws_lb.app.zone_id
    evaluate_target_health = false
  }

  depends_on = [aws_lb_listener.https]
}
