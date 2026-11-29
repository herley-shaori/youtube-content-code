# ECS Exec

Tutorials on running commands inside a container on Amazon ECS without SSH, built in
the Jakarta Region (`ap-southeast-3`). Each use case has its own folder with the
application code in `app/` and the infrastructure code in `terraform/`.

| Use case | What it shows |
| --- | --- |
| [fargate-exec](fargate-exec/) | A website on Fargate with no inbound port, and a shell inside its running container through ECS Exec |
