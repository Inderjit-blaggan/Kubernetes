output "installed_addons" {
  value = module.eks_addons.addon_names
}

output "addon_versions" {
  value = module.eks_addons.addon_versions
}

output "argocd_namespace" {
  value = module.argocd.namespace
}
