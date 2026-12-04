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

variable "vpc_cidr" {
  description = "CIDR of the lab VPC. The Route 53 Resolver listens on this network address plus two."
  type        = string
  default     = "10.0.0.0/16"
}

variable "enable_dns_support" {
  description = "VPC attribute that switches the Route 53 Resolver (VPC+2) on. Set false to see queries from the instance time out."
  type        = bool
  default     = true
}

variable "enable_dns_hostnames" {
  description = "VPC attribute that gives instances with a public IP a public DNS hostname. Set false to see that name disappear."
  type        = bool
  default     = true
}

variable "client_instance_type" {
  description = "Instance type of the client. t4g.nano is the cheapest type offered in ap-southeast-3; it is Graviton, so the AMI is arm64."
  type        = string
  default     = "t4g.nano"
}
