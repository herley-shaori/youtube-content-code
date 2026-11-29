output "cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "service_name" {
  value = aws_ecs_service.web.name
}

output "container_name" {
  value = local.container_name
}

output "security_group_id" {
  description = "Security group of the task. It has no inbound rule."
  value       = aws_security_group.task.id
}

output "exec_enabled" {
  description = "Whether new tasks of the service accept ECS Exec."
  value       = aws_ecs_service.web.enable_execute_command
}

output "exec_log_group" {
  description = "Log group that records every ECS Exec session."
  value       = aws_cloudwatch_log_group.exec.name
}
