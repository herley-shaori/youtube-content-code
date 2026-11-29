# A shell inside a Fargate container with ECS Exec

A small website runs on Amazon ECS Fargate. Nothing can connect to it from the
network: the security group of the task has no inbound rule, so there is no port 22
and no SSH. The lab shows how to look inside the running container anyway, with ECS
Exec.

The lab is built in three steps, one commit each, so the difference between them is
easy to read:

1. **Starting state (this commit).** The website runs and ECS Exec is off. A request
   to run a command in the container is refused.
2. **Turning ECS Exec on.** The Terraform change that enables it.
3. **Result.** The same request now opens a shell in the container.

## Video

Not published yet.

## Prerequisites

- Terraform 1.10 or newer.
- AWS CLI version 2 and the
  [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html),
  which `aws ecs execute-command` needs on your computer.
- An AWS account with a default VPC in the Region you use, and permission to create
  ECS, IAM, CloudWatch Logs and security group resources.

## Folder contents

| Path | What it is |
| --- | --- |
| `app/start.sh` | Start script of the container: writes the nginx configuration and the page, then starts nginx |
| `terraform/main.tf` | Security group, ECS cluster, roles, task definition and service |
| `terraform/tests/` | Sanity tests that plan against a mocked provider and never call AWS |

The container is the stock nginx image from the Amazon ECR Public Gallery. Terraform
passes `app/start.sh` to it as the container command, so there is no image to build
and no image repository to create.

## Configuration

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Fill in `account_id` and `aws_profile`. The Region defaults to `ap-southeast-3`.

One Fargate task (0.25 vCPU, 0.5 GB) with a public IPv4 address runs for as long as
the lab exists. That costs a few US cents per hour. Remove the lab when you are done.

## How to run

```sh
terraform init
terraform validate
terraform test
terraform plan
```

Review the plan, then:

```sh
terraform apply
```

## Expected result

Find the running task and ask for a shell in its container:

```sh
aws ecs list-tasks --cluster fargate-exec-stg --service-name website
aws ecs execute-command --cluster fargate-exec-stg --task <task-id> \
  --container web --interactive --command "/bin/sh"
```

In the starting state the request is refused, because ECS Exec was not enabled when
the task was started:

```sh
aws ecs describe-tasks --cluster fargate-exec-stg --tasks <task-id> \
  --query "tasks[0].enableExecuteCommand"
```

returns `false`.

## Clean up

```sh
terraform destroy
```

Run it from the same folder and with the same state.

## Notes and limitations

- The task sits in a public subnet of the default VPC and gets a public IP address,
  only so that it can pull its image and reach AWS APIs without a NAT gateway. Its
  security group still lets nothing in. Outside a lab, use private subnets with a NAT
  gateway or VPC endpoints.
- The website is an illustration. The subject of the lab is how to reach a running
  container, not the website.
