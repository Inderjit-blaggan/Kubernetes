output "state_bucket" {
  description = "Name of the state bucket. Use it in each layer's backend.hcl."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_arn" {
  value = aws_s3_bucket.state.arn
}

output "kms_key_arn" {
  description = "Customer-managed key ARN, or null in AES256 mode"
  value       = local.use_kms ? aws_kms_key.state[0].arn : null
}

output "access_log_bucket" {
  value = aws_s3_bucket.logs.bucket
}

output "lock_mechanism" {
  description = "State locking method. S3 native (use_lockfile), no DynamoDB table."
  value       = "s3-native"
}
