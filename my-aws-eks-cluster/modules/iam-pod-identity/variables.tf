variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "role_name" {
  description = "Name of the IAM role to create"
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace for the service account"
  type        = string
}

variable "service_account" {
  description = "Kubernetes service account name"
  type        = string
}

variable "policy_arns" {
  description = "List of IAM policy ARNs to attach to this role"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags to attach to the IAM role"
  type        = map(string)
  default     = {}
}

