variable "argocd_version" {
  description = "ArgoCD Helm chart version"
  type        = string
  default     = "7.7.13" # Or latest stable chart version
}

variable "namespace" {
  description = "Namespace to install ArgoCD in"
  type        = string
  default     = "argocd"
}

variable "gitops_repo_url" {
  description = "Git repository URL for root ArgoCD applications (optional)"
  type        = string
  default     = ""
}

variable "gitops_target_revision" {
  description = "Target revision / branch for the root repository"
  type        = string
  default     = "main"
}


variable "gitops_path" {
  description = "Folder in the GitOps repo holding the child Application manifests"
  type        = string
  default     = "gitops/apps"
}
