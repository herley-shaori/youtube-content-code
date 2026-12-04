# Sanity tests with a mocked provider. They plan only and never call AWS. Run: terraform test

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["ap-southeast-3a", "ap-southeast-3b"] }
  }
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-00000000000000000" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  account_id  = "123456789012"
  aws_profile = "x"
}

run "client_is_the_cheapest_type_with_imdsv2" {
  command = plan

  assert {
    condition     = aws_instance.client.instance_type == "t4g.nano"
    error_message = "The client must stay on the cheapest instance type."
  }
  assert {
    condition     = aws_instance.client.metadata_options[0].http_tokens == "required"
    error_message = "IMDSv2 must be required."
  }
}

run "vpc_dns_attributes_default_on" {
  command = plan

  assert {
    condition     = aws_vpc.lab.enable_dns_support && aws_vpc.lab.enable_dns_hostnames
    error_message = "Both VPC DNS attributes must default to true."
  }
  assert {
    condition     = output.vpc_resolver_ip == "10.0.0.2"
    error_message = "The resolver address must be the VPC network address plus two."
  }
}

run "dns_attributes_follow_the_variables" {
  command = plan

  variables {
    enable_dns_support   = false
    enable_dns_hostnames = false
  }

  assert {
    condition     = !aws_vpc.lab.enable_dns_support && !aws_vpc.lab.enable_dns_hostnames
    error_message = "The variables must drive the two VPC DNS attributes."
  }
}
