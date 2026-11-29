# Sanity tests with a mocked provider. They plan only and never call AWS. Run: terraform test

mock_provider "aws" {
  override_data {
    target = data.aws_vpc.default
    values = { id = "vpc-1" }
  }
  override_data {
    target = data.aws_subnets.public
    values = { ids = ["subnet-a", "subnet-b"] }
  }
  override_data {
    target = data.aws_iam_policy_document.ecs_tasks
    values = { json = "{}" }
  }
}

variables {
  account_id  = "123456789012"
  aws_profile = "x"
}

# The configuration declares no inbound rule for the task. Its only rule lets it call out.
run "task_only_calls_out_over_https" {
  command = plan
  assert {
    condition     = aws_vpc_security_group_egress_rule.task_https.from_port == 443 && aws_vpc_security_group_egress_rule.task_https.to_port == 443
    error_message = "the task may only call out over HTTPS"
  }
}

run "website_runs_on_fargate" {
  command = plan
  assert {
    condition     = aws_ecs_service.web.launch_type == "FARGATE" && aws_ecs_service.web.desired_count == 1
    error_message = "the website must run as one Fargate task"
  }
  assert {
    condition     = strcontains(aws_ecs_task_definition.web.container_definitions, "APP_GREETING")
    error_message = "the greeting must reach the container as APP_GREETING"
  }
}

run "exec_is_off_by_default" {
  command = plan
  assert {
    condition     = aws_ecs_service.web.enable_execute_command == false
    error_message = "ECS Exec must be off in the starting state"
  }
}
