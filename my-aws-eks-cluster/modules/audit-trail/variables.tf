variable "enabled" {
  description = "Create the CloudTrail trail. false = nothing is created."
  type        = bool
  default     = false
}

variable "trail_name" {
  type    = string
  default = "org-audit-trail"
}

variable "is_organization_trail" {
  description = "true = organization trail (must run in the management account). false = this account only."
  type        = bool
  default     = true
}

variable "state_bucket_name" {
  description = "Terraform state bucket. Its object-level (data) events are recorded."
  type        = string
}

variable "audit_bucket_name" {
  description = "Audit log bucket in the logging account (from audit-log-bucket)"
  type        = string
  default     = null
}

variable "audit_kms_key_arn" {
  description = "KMS key ARN in the logging account used to encrypt trail logs"
  type        = string
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
