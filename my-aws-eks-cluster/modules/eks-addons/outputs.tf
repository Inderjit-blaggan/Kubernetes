output "addon_names" {
  description = "Installed EKS addon names"
  value = [
    aws_eks_addon.pod_identity.addon_name,
    aws_eks_addon.coredns.addon_name,
    aws_eks_addon.kube_proxy.addon_name,
    aws_eks_addon.vpc_cni.addon_name,
    aws_eks_addon.ebs_csi.addon_name,
  ]
}

output "addon_versions" {
  description = "Resolved addon versions"
  value       = local.version
}

output "vpc_cni_role_arn" {
  description = "Pod Identity role used by VPC CNI"
  value       = aws_iam_role.vpc_cni.arn
}

output "ebs_csi_role_arn" {
  description = "Pod Identity role used by the EBS CSI driver"
  value       = aws_iam_role.ebs_csi.arn
}
