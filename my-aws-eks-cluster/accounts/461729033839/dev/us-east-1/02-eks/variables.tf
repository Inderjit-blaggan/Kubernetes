variable "aws_region" {
  description = "AWS region for this layer (from region.tfvars)"
  type        = string
}

variable "environment" {
  description = "Environment name (from account.tfvars)"
  type        = string
}

variable "terraform_role_name" {
  description = "Name of the Terraform execution role (from account.tfvars)"
  type        = string
}


variable "state_bucket" {
  description = "State bucket name (from account.tfvars), used to read 01-vpc outputs"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.36"
}

variable "endpoint_public_access" {
  description = "Enable public API endpoint (keep false; use VPN/bastion)"
  type        = bool
  default     = false
}

variable "public_access_cidrs" {
  description = "CIDRs allowed on the public endpoint when enabled"
  type        = list(string)
  default     = []
}

variable "admin_principal_arns" {
  description = "IAM role/user ARNs granted cluster admin via access entries"
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Control plane log retention in days"
  type        = number
  default     = 90
}

variable "node_groups" {
  description = "Managed node group definitions"
  type = map(object({
    instance_types = list(string)
    capacity_type  = optional(string, "ON_DEMAND")
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size      = optional(number, 50)
    labels         = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
  }))
  default = {}
}

variable "aws_account_id" {
  description = "AWS account ID (from account.tfvars), used to build the remote state key"
  type        = string
}
