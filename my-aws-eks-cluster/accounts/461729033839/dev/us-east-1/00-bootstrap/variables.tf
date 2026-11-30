variable "aws_region" {
  description = "AWS region for this layer (from region.tfvars)"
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
  description = "Name of the Terraform execution role (from account.tfvars)"
  type        = string
}


variable "product" {
  description = "Product segment of the bucket name"
  type        = string
}

variable "encryption_mode" {
  description = "AES256 or KMS"
  type        = string
  default     = "AES256"
}

variable "break_glass_role_arn" {
  description = "Break-glass role ARN, or null until it exists"
  type        = string
  default     = null
}

variable "alert_sns_topic_arn" {
  description = "SNS topic for break-glass alerts, or null"
  type        = string
  default     = null
}

variable "kms_deletion_window_days" {
  description = "KMS deletion window (KMS mode only)"
  type        = number
  default     = 30
}

variable "noncurrent_version_retention_days" {
  description = "Days to keep old state versions"
  type        = number
  default     = 90
}

variable "access_log_retention_days" {
  description = "Days to keep access logs"
  type        = number
  default     = 365
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
