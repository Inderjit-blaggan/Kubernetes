output "namespace" {
  description = "Namespace where ArgoCD was installed"
  value       = helm_release.argocd.namespace
}

output "helm_release_name" {
  description = "Release name of the ArgoCD helm chart"
  value       = helm_release.argocd.name
}

