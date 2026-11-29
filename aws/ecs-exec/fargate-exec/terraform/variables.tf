variable "account_id" {
  description = "AWS account that runs the lab. Terraform refuses to touch any other account."
  type        = string
}

variable "aws_profile" {
  description = "Local AWS CLI profile used by Terraform."
  type        = string
}

variable "assume_role_name" {
  description = "Role to assume in account_id, for example OrganizationAccountAccessRole. Null uses the profile directly."
  type        = string
  default     = null
}

variable "aws_region" {
  type    = string
  default = "ap-southeast-3"
}

variable "environment" {
  description = "Short environment name, used in resource names and shown on the page."
  type        = string
  default     = "stg"
}

variable "image" {
  description = "Container image of the website. The stock nginx image from the Amazon ECR Public Gallery."
  type        = string
  default     = "public.ecr.aws/nginx/nginx:stable"
}

variable "greeting" {
  description = "Text shown on the page. It reaches the container as the environment variable APP_GREETING."
  type        = string
  default     = "Hello from inside Fargate"
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the IAM roles this lab creates. Null means none. Set it when your account only lets you create roles that carry a boundary."
  type        = string
  default     = null
}
