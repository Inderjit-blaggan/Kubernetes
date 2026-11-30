output "bucket_name" {
  value = var.enabled ? aws_s3_bucket.logs[0].bucket : null
}

output "kms_key_arn" {
  description = "Use as audit_kms_key_arn in the audit-trail module (in the management account)"
  value       = var.enabled ? aws_kms_key.logs[0].arn : null
}
