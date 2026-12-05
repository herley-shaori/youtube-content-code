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
  description = "Cloudflare zone that holds the domain (the parent zone), for example example.com."
  type        = string
}

variable "delegated_zone" {
  description = "Subdomain handed over to Route 53 (the child zone), for example aws.example.com."
  type        = string

  validation {
    condition     = endswith(var.delegated_zone, ".${var.cloudflare_zone_name}")
    error_message = "delegated_zone must be a subdomain of cloudflare_zone_name."
  }
}

variable "weighted_label" {
  description = "Label of the weighted name inside the delegated zone."
  type        = string
  default     = "web"
}

variable "failover_label" {
  description = "Label of the failover name inside the delegated zone."
  type        = string
  default     = "shop"
}

variable "alias_label" {
  description = "Label of the alias name that points at the load balancer. Its certificate is recorded in public Certificate Transparency logs."
  type        = string
  default     = "app"
}

variable "weights" {
  description = "Weights of server 1 and server 2 on the weighted name."
  type        = list(number)
  default     = [90, 10]

  validation {
    condition     = length(var.weights) == 2
    error_message = "Give exactly two weights, one per server."
  }
}

variable "primary_running" {
  description = "false stops server 1 (the primary), which makes its health check fail and triggers the failover."
  type        = bool
  default     = true
}

variable "instance_type" {
  type    = string
  default = "t4g.nano"
}

variable "vpc_cidr" {
  description = "CIDR of the lab VPC."
  type        = string
  default     = "10.2.0.0/16"
}
