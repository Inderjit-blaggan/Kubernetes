output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = aws_eks_cluster.this.name
}

output "cluster_arn" {
  description = "ARN of the EKS cluster"
  value       = aws_eks_cluster.this.arn
}

output "cluster_version" {
  description = "Kubernetes version running on the control plane"
  value       = aws_eks_cluster.this.version
}

output "cluster_endpoint" {
  description = "Endpoint for the EKS control plane API"
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64 encoded CA certificate for the cluster"
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Additional security group attached to the control plane"
  value       = aws_security_group.cluster.id
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL of the cluster"
  value       = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

output "cluster_iam_role_arn" {
  description = "IAM role ARN of the control plane"
  value       = aws_iam_role.cluster.arn
}

output "secrets_kms_key_arn" {
  description = "KMS key ARN used for Kubernetes secrets encryption"
  value       = aws_kms_key.eks_secrets.arn
}
