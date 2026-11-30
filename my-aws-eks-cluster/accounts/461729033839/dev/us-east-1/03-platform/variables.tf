variable "aws_region" {
  description = "AWS region for this layer (from region.tfvars)"
  type        = string
}

variable "environment" {
  description = "Environment name (from account.tfvars)"
  type        = string
}

variable "terraform_role_name" {
  description = "Name of the Terraform execution role (from account.tfvars)"
  type        = string
}


variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version (resolves compatible addon versions)"
  type        = string
  default     = "1.36"
}

variable "addon_versions" {
  description = "Optional exact addon version overrides"
  type        = map(string)
  default     = {}
}

variable "argocd_version" {
  description = "ArgoCD Helm chart version"
  type        = string
  default     = "7.7.13"
}

variable "aws_account_id" {
  description = "AWS account ID (from account.tfvars)"
  type        = string
}

variable "state_bucket" {
  description = "State bucket name (from account.tfvars), used to read 01-vpc outputs"
  type        = string
}

variable "gitops_repo_url" {
  description = "GitOps repo URL (HTTPS) that ArgoCD syncs. Empty = no root app yet."
  type        = string
  default     = ""
}

variable "gitops_target_revision" {
  description = "Branch or tag of the GitOps repo"
  type        = string
  default     = "main"
}
