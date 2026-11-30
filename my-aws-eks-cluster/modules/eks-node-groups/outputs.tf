output "node_role_arn" {
  description = "IAM role ARN attached to worker nodes"
  value       = aws_iam_role.node.arn
}

output "node_group_names" {
  description = "Names of the created managed node groups"
  value       = [for ng in aws_eks_node_group.this : ng.node_group_name]
}
