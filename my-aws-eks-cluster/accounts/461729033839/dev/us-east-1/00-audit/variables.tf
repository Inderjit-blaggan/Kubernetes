variable "aws_region" {
  description = "AWS region (from region.tfvars)"
  type        = string
}

variable "environment" {
  description = "Environment name (from account.tfvars)"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID (from account.tfvars)"
  type        = string
}

variable "terraform_role_name" {
  description = "Terraform execution role (from account.tfvars)"
  type        = string
}

variable "state_bucket" {
  description = "Terraform state bucket (from account.tfvars)"
  type        = string
}

variable "enable_audit_trail" {
  description = "Create the CloudTrail trail and its data events. Off for dev."
  type        = bool
  default     = false
}

variable "trail_name" {
  description = "Trail name"
  type        = string
  default     = "org-audit-trail"
}

variable "is_organization_trail" {
  description = "Organization trail (run in the management account only)"
  type        = bool
  default     = true
}

variable "audit_bucket_name" {
  description = "Audit log bucket in the logging account. Required when enabled."
  type        = string
  default     = null
}

variable "audit_kms_key_arn" {
  description = "KMS key ARN in the logging account. Required when enabled."
  type        = string
  default     = null
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
