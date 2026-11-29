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
  override_data {
    target = data.aws_iam_policy_document.exec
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

run "exec_is_on" {
  command = plan
  assert {
    condition     = aws_ecs_service.web.enable_execute_command == true
    error_message = "ECS Exec must be on for the service"
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.exec.statement : s if contains(s.actions, "ssmmessages:OpenDataChannel")]) == 1
    error_message = "the task role must be allowed to open session channels"
  }
}

run "running_task_is_replaced" {
  command = plan
  assert {
    condition     = aws_ecs_service.web.force_new_deployment == true && aws_ecs_service.web.triggers["redeploy"] == "ecs-exec-on"
    error_message = "the service must start a new deployment so the running task picks up ECS Exec"
  }
}

run "sessions_are_logged" {
  command = plan
  assert {
    condition     = aws_ecs_cluster.main.configuration[0].execute_command_configuration[0].logging == "OVERRIDE"
    error_message = "the cluster must send ECS Exec sessions to its own log group"
  }
  assert {
    condition     = aws_cloudwatch_log_group.exec.name == "/ecs-exec/fargate-exec-stg"
    error_message = "unexpected name for the session log group"
  }
}
