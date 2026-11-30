variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "aws_region" {
  description = "AWS region (the controller can't read it from IMDS, pods have hop limit 1)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID (the controller can't read it from IMDS, pods have hop limit 1)"
  type        = string
}

variable "chart_version" {
  description = "aws-load-balancer-controller Helm chart version (1.13.3 = controller v2.13.3)"
  type        = string
  default     = "1.13.3"
}

variable "namespace" {
  description = "Namespace for the controller"
  type        = string
  default     = "kube-system"
}

variable "service_account" {
  description = "Service account name used by the controller"
  type        = string
  default     = "aws-load-balancer-controller"
}

variable "replica_count" {
  description = "Controller replicas. 1 for dev (single node), 2 for prod."
  type        = number
  default     = 1
}

variable "tags" {
  description = "Tags for IAM resources"
  type        = map(string)
  default     = {}
}
