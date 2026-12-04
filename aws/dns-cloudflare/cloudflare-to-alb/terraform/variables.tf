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
  description = "Short environment name, used in tags."
  type        = string
  default     = "stg"
}

variable "cloudflare_api_token" {
  description = "Token with Zone Read and DNS Edit on the zone. Pass it as TF_VAR_cloudflare_api_token."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "cloudflare_zone_name" {
  description = "Cloudflare zone that holds the name, for example example.com."
  type        = string
}

variable "hostname" {
  description = "Name to point at the load balancer, for example app.example.com. The certificate for this name is recorded in public Certificate Transparency logs."
  type        = string
}

variable "proxied" {
  description = "Proxy status of the application record. false is DNS only (visitors reach the ALB directly), true is proxied (visitors reach Cloudflare, which connects to the ALB)."
  type        = bool
  default     = false
}

variable "vpc_cidr" {
  description = "CIDR of the lab VPC."
  type        = string
  default     = "10.1.0.0/16"
}
