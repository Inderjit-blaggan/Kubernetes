variable "enabled" {
  description = "Create the audit log bucket. false = nothing is created."
  type        = bool
  default     = false
}

variable "bucket_name" {
  description = "Name of the audit log bucket (must be globally unique and 63 characters or fewer)"
  type        = string
  default     = null
}

variable "management_account_id" {
  description = "Account ID of the AWS Organizations management account that owns the organization trail"
  type        = string
  default     = null
}

variable "retention_days" {
  description = "Object Lock COMPLIANCE retention in days. Objects cannot be deleted before this."
  type        = number
  default     = 365
}

variable "archive_after_days" {
  description = "Move logs to Glacier after this many days (must be less than retention_days)"
  type        = number
  default     = 90
}

variable "tags" {
  type    = map(string)
  default = {}
}
