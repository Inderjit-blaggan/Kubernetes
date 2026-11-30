variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the node groups. Must match the control plane."
  type        = string
  default     = "1.36"
}

variable "environment" {
  description = "Target deployment environment"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs where nodes are placed (spread across AZs)"
  type        = list(string)
}

variable "ami_type" {
  description = "EKS managed node AMI type"
  type        = string
  default     = "AL2023_x86_64_STANDARD"
}

variable "node_groups" {
  description = "Map of managed node group configurations"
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

  validation {
    condition     = alltrue([for v in values(var.node_groups) : contains(["ON_DEMAND", "SPOT"], v.capacity_type)])
    error_message = "capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "tags" {
  description = "Tags to attach to node groups and nodes"
  type        = map(string)
  default     = {}
}
