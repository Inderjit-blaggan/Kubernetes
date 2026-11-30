output "policy_arn" {
  description = "ARN of the controller IAM policy"
  value       = aws_iam_policy.this.arn
}

output "release_name" {
  description = "Helm release name of the controller"
  value       = helm_release.this.name
}
