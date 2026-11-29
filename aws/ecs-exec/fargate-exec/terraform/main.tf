# A small website on Amazon ECS Fargate with no way in from the network: its security
# group has no inbound rule at all. ECS Exec is turned on, so an authorized caller can
# still run commands inside the running container.

provider "aws" {
  profile             = var.aws_profile
  region              = var.aws_region
  allowed_account_ids = [var.account_id]

  dynamic "assume_role" {
    for_each = var.assume_role_name == null ? [] : [var.assume_role_name]
    content {
      role_arn     = "arn:aws:iam::${var.account_id}:role/${assume_role.value}"
      session_name = "terraform-fargate-exec"
    }
  }

  default_tags {
    tags = {
      "app-name"  = "fargate-exec"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

locals {
  name           = "fargate-exec-${var.environment}"
  container_name = "web"
}

# --- Network: the default VPC and its public subnets ------------------------------

# ponytail: public subnets with a public task IP, so no NAT gateway is needed to pull
# the image. Use private subnets with NAT or VPC endpoints outside a lab.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# No inbound rule: nothing can connect to the task, on port 22 or any other port.
resource "aws_security_group" "task" {
  name        = "${local.name}-task"
  description = "Website task: no inbound rule, HTTPS out only"
  vpc_id      = data.aws_vpc.default.id
}

# The task only calls out: to pull the image, to write logs and to reach AWS APIs.
resource "aws_vpc_security_group_egress_rule" "task_https" {
  security_group_id = aws_security_group.task.id
  description       = "HTTPS to pull the image and reach AWS APIs"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# --- Cluster and logs ---------------------------------------------------------------

resource "aws_ecs_cluster" "main" {
  name = local.name

  # Every ECS Exec session in this cluster is written to a log group: the commands
  # that were typed and what they printed.
  configuration {
    execute_command_configuration {
      logging = "OVERRIDE"

      log_configuration {
        cloud_watch_log_group_name = aws_cloudwatch_log_group.exec.name
      }
    }
  }
}

resource "aws_cloudwatch_log_group" "web" {
  name              = "/ecs/${local.name}"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "exec" {
  name              = "/ecs-exec/${local.name}"
  retention_in_days = 7
}

# --- Roles ----------------------------------------------------------------------------

data "aws_iam_policy_document" "ecs_tasks" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# Used by ECS itself to pull the image and write the container logs.
resource "aws_iam_role" "task_execution" {
  name                 = "${local.name}-task-execution"
  assume_role_policy   = data.aws_iam_policy_document.ecs_tasks.json
  permissions_boundary = var.permissions_boundary_arn
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Used by the container while it runs. The website calls no AWS API. The role only
# carries what ECS Exec needs.
resource "aws_iam_role" "task" {
  name                 = "${local.name}-task"
  assume_role_policy   = data.aws_iam_policy_document.ecs_tasks.json
  permissions_boundary = var.permissions_boundary_arn
}

data "aws_iam_policy_document" "exec" {
  # The agent that ECS adds to the task opens the session through Systems Manager.
  # It connects from inside the task outwards, so no inbound port is needed.
  statement {
    sid = "OpenSessionChannels"
    actions = [
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"]
  }

  # The same agent writes each session to the log group of the cluster.
  statement {
    sid       = "FindSessionLogGroup"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"]
  }

  statement {
    sid       = "WriteSessionLog"
    actions   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.exec.arn}:*"]
  }
}

resource "aws_iam_role_policy" "exec" {
  name   = "ecs-exec"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.exec.json
}

# --- Task and service -----------------------------------------------------------------

resource "aws_ecs_task_definition" "web" {
  family                   = local.name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([{
    name      = local.container_name
    image     = var.image
    essential = true

    # The stock image, started by the script in app/.
    entryPoint = ["/bin/sh", "-c"]
    command    = [file("${path.module}/../app/start.sh")]

    environment = [
      { name = "APP_NAME", value = local.name },
      { name = "APP_ENVIRONMENT", value = var.environment },
      { name = "APP_GREETING", value = var.greeting },
    ]

    portMappings = [{ containerPort = 80, protocol = "tcp" }]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.web.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = local.container_name
      }
    }
  }])
}

resource "aws_ecs_service" "web" {
  name            = "website"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.web.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  # ECS Exec is on: ECS adds its agent to every task this service starts from now on.
  enable_execute_command = true

  # A task that is already running keeps the settings it started with. Changing the
  # value below starts a new deployment, which replaces the task.
  force_new_deployment = true
  triggers = {
    redeploy = "ecs-exec-on"
  }

  # Apply returns once the task is running.
  wait_for_steady_state = true

  network_configuration {
    subnets          = data.aws_subnets.public.ids
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = true
  }
}
