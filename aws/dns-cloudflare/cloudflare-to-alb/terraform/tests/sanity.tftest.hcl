# Sanity tests with mocked providers. They plan only and never call AWS or Cloudflare. Run: terraform test

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["ap-southeast-3a", "ap-southeast-3b"] }
  }
}

mock_provider "cloudflare" {}

variables {
  account_id           = "123456789012"
  aws_profile          = "x"
  cloudflare_api_token = "test-token-not-real"
  cloudflare_zone_name = "example.com"
  hostname             = "app.example.com"
}

run "alb_serves_https_with_a_fixed_response" {
  command = plan

  assert {
    condition     = aws_lb_listener.https.port == 443 && aws_lb_listener.https.protocol == "HTTPS"
    error_message = "The only listener must be HTTPS on 443."
  }
  assert {
    condition     = aws_lb_listener.https.default_action[0].type == "fixed-response"
    error_message = "The lab must not need an instance behind the ALB."
  }
  assert {
    condition     = length(aws_subnet.public) == 2
    error_message = "An internet-facing ALB needs two public subnets."
  }
}

run "validation_record_is_never_proxied" {
  command = plan

  variables {
    proxied = true
  }

  assert {
    condition     = cloudflare_dns_record.validation.proxied == false
    error_message = "ACM must read the validation CNAME as written."
  }
  assert {
    condition     = cloudflare_dns_record.app.proxied == true
    error_message = "var.proxied must drive the application record."
  }
}

run "application_record_defaults_to_dns_only" {
  command = plan

  assert {
    condition     = cloudflare_dns_record.app.proxied == false && cloudflare_dns_record.app.type == "CNAME"
    error_message = "The application record must default to a DNS only CNAME."
  }
  assert {
    condition     = output.url == "https://app.example.com"
    error_message = "The URL must be built from the hostname."
  }
}
