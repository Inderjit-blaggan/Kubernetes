variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version of the cluster (used to resolve compatible addon versions)"
  type        = string
  default     = "1.36"
}

variable "addon_versions" {
  description = "Optional exact addon version overrides, keyed by addon name. Empty = AWS default for cluster_version."
  type        = map(string)
  default     = {}
}

variable "enable_prefix_delegation" {
  description = "Enable IPv4 prefix delegation on VPC CNI to increase pods per node"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags to apply to addons and IAM resources"
  type        = map(string)
  default     = {}
}
