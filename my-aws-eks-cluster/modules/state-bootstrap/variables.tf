variable "aws_account_id" {
  description = "12-digit AWS account ID this bootstrap is for. Checked against the caller identity."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must be exactly 12 digits."
  }
}

variable "aws_region" {
  description = "Region for the state bucket (for example us-east-1)"
  type        = string
}

variable "product" {
  description = "Product segment of the bucket name (for example blaggan)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}$", var.product))
    error_message = "product must be lowercase letters, digits and hyphens, 2 to 31 characters."
  }
}

variable "envtype" {
  description = "Environment segment of the bucket name"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.envtype)
    error_message = "envtype must be dev, staging or prod."
  }
}

variable "terraform_role_arn" {
  description = "The only principal allowed to write state (CI or Atlantis execution role)"
  type        = string
}

variable "break_glass_role_arn" {
  description = "Optional break-glass role. Read-only on state; its use can raise an alert. null = not created yet."
  type        = string
  default     = null
}

variable "alert_sns_topic_arn" {
  description = "Optional SNS topic for break-glass alerts. Only used when break_glass_role_arn is also set. The topic policy must allow events.amazonaws.com to publish."
  type        = string
  default     = null
}

variable "encryption_mode" {
  description = "AES256 (AWS-managed) or KMS (customer-managed key with rotation and an audit trail)"
  type        = string
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "KMS"], var.encryption_mode)
    error_message = "encryption_mode must be AES256 or KMS."
  }
}

variable "kms_deletion_window_days" {
  description = "Deletion window for the customer-managed key (KMS mode only), 7 to 30 days"
  type        = number
  default     = 30

  validation {
    condition     = var.kms_deletion_window_days >= 7 && var.kms_deletion_window_days <= 30
    error_message = "kms_deletion_window_days must be between 7 and 30."
  }
}

variable "noncurrent_version_retention_days" {
  description = "Days to keep old (noncurrent) state versions"
  type        = number
  default     = 90
}

variable "access_log_retention_days" {
  description = "Days to keep S3 server access logs in the per-account log bucket"
  type        = number
  default     = 365
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
