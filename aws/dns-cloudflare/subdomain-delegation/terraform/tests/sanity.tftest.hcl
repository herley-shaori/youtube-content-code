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
  delegated_zone       = "aws.example.com"
}

run "subdomain_is_delegated_with_four_ns_records" {
  command = plan

  assert {
    condition     = aws_route53_zone.delegated.name == "aws.example.com"
    error_message = "The hosted zone must carry the delegated name."
  }
  assert {
    condition     = length(cloudflare_dns_record.delegation) == 4 && alltrue([for r in cloudflare_dns_record.delegation : r.type == "NS" && r.name == "aws.example.com"])
    error_message = "The parent zone needs one NS record per Route 53 name server."
  }
}

run "weighted_name_splits_ninety_ten_by_default" {
  command = plan

  assert {
    condition     = [for r in aws_route53_record.weighted : r.weighted_routing_policy[0].weight] == [90, 10]
    error_message = "Default weights must be 90 and 10."
  }
  assert {
    condition     = alltrue([for r in aws_route53_record.weighted : r.name == "web.aws.example.com"])
    error_message = "Both weighted records must share one name."
  }
}

run "failover_name_has_a_checked_primary_and_a_secondary" {
  command = plan

  assert {
    condition     = aws_route53_record.failover_primary.failover_routing_policy[0].type == "PRIMARY" && aws_route53_record.failover_secondary.failover_routing_policy[0].type == "SECONDARY"
    error_message = "The failover name needs one PRIMARY and one SECONDARY record."
  }
  assert {
    condition     = aws_route53_health_check.primary.type == "HTTP" && aws_route53_health_check.primary.port == 80
    error_message = "The primary must be watched by an HTTP health check."
  }
}

run "stopping_the_primary_is_a_variable" {
  command = plan

  variables {
    primary_running = false
  }

  assert {
    condition     = aws_ec2_instance_state.primary.state == "stopped"
    error_message = "primary_running = false must stop server 1."
  }
}

run "delegated_zone_must_sit_under_the_cloudflare_zone" {
  command = plan

  variables {
    delegated_zone = "aws.other.org"
  }

  expect_failures = [var.delegated_zone]
}
