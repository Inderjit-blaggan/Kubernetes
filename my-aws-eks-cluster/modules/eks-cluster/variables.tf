variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the cluster"
  type        = string
  default     = "1.36"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where the cluster will be deployed"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for the control plane ENIs (at least two AZs)"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "EKS requires subnets in at least two availability zones."
  }
}

variable "authentication_mode" {
  description = "EKS authentication mode. API = access entries only (recommended for new clusters)."
  type        = string
  default     = "API"

  validation {
    condition     = contains(["API", "API_AND_CONFIG_MAP"], var.authentication_mode)
    error_message = "authentication_mode must be API or API_AND_CONFIG_MAP."
  }
}

variable "endpoint_private_access" {
  description = "Enable the private API server endpoint (nodes use this)"
  type        = bool
  default     = true
}

variable "endpoint_public_access" {
  description = "Enable the public API server endpoint. Disabled by default; enable only with restricted CIDRs."
  type        = bool
  default     = false
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public endpoint. Must not be 0.0.0.0/0."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.public_access_cidrs, "0.0.0.0/0")
    error_message = "Do not open the public EKS endpoint to 0.0.0.0/0. Use specific CIDRs or VPN ranges."
  }
}

variable "admin_principal_arns" {
  description = "IAM role/user ARNs granted cluster admin via access entries. Must include the Terraform/CI role, otherwise nothing can manage the cluster after creation."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.admin_principal_arns) > 0
    error_message = "Set at least one admin principal ARN (the Terraform/CI execution role). API auth mode does not grant the creator admin rights."
  }
}

variable "log_retention_days" {
  description = "Retention in days for control plane logs"
  type        = number
  default     = 90
}

variable "tags" {
  description = "Tags to attach to cluster resources"
  type        = map(string)
  default     = {}
}
