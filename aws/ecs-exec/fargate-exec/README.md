# A shell inside a Fargate container with ECS Exec

A small website runs on Amazon ECS Fargate. Nothing can connect to it from the
network: the security group of the task has no inbound rule, so there is no port 22
and no SSH. The lab shows how to look inside the running container anyway, with ECS
Exec.

The lab is built in three steps, one commit each, so the difference between them is
easy to read in the history of this folder:

1. **Starting state.** The website runs and ECS Exec is off. A request to run a
   command in the container is refused.
2. **Turning ECS Exec on.** The service sets `enable_execute_command = true`, the
   task role gets the permissions the ECS Exec agent needs, and the cluster records
   every session in a log group. The task that is already running still refuses.
3. **A new deployment.** The service replaces the running task. The same request
   now opens a shell in the container.

The code in this folder is the final state. To follow the steps yourself, check out
each of the three commits in turn and apply it.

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

Find the running task:

```sh
aws ecs list-tasks --cluster fargate-exec-stg --service-name website
```

**Starting state.** Asking for a shell is refused, because ECS Exec was not enabled
when the task was started:

```sh
aws ecs execute-command --cluster fargate-exec-stg --task <task-id> \
  --container web --interactive --command "/bin/sh"
```

```text
An error occurred (InvalidParameterException) when calling the ExecuteCommand
operation: The execute command failed because execute command was not enabled when
the task was run or the execute command agent isn't running.
```

**After turning ECS Exec on, before the new deployment.** The service reports
`enableExecuteCommand: true`, but the running task still reports `false` and gives
the same error. A task keeps the settings it was started with.

**After the new deployment.** The new task is ready:

```sh
aws ecs describe-tasks --cluster fargate-exec-stg --tasks <task-id> \
  --query "tasks[0].{exec:enableExecuteCommand,agents:containers[0].managedAgents[].[name,lastStatus]}"
```

shows `true` and `ExecuteCommandAgent` in status `RUNNING`. The same
`execute-command` request now opens a shell. Things to try inside:

```sh
env | grep APP_                          # the environment the container received
cat /etc/nginx/conf.d/default.conf       # the configuration nginx is using
curl -s http://localhost/health          # the website, from inside: ok
curl -s https://checkip.amazonaws.com    # outbound HTTPS works
```

A single command works without a shell too:

```sh
aws ecs execute-command --cluster fargate-exec-stg --task <task-id> \
  --container web --interactive --command "cat /etc/nginx/conf.d/default.conf"
```

The security group still has no inbound rule. The session is opened from inside the
task, through AWS Systems Manager.

**The trail.** Every request, refused or not, is a CloudTrail event named
`ExecuteCommand` with the caller, the task, the container and the command. What
happened inside each session is in the log group `/ecs-exec/fargate-exec-stg`, one
log stream per session.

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
- A caller needs the IAM permission `ecs:ExecuteCommand`. A read-only role can see
  the task but cannot open a session. The permission can be limited to one cluster.
- Commands run as root inside the container, and anything changed there is gone when
  the task is replaced. Use ECS Exec to look, and fix things through code and a new
  deployment.
- The session log needs `script` and `cat` in the image. The stock nginx image has
  both.
- The website is an illustration. The subject of the lab is how to reach a running
  container, not the website.
