output "trail_arn" {
  value = var.enabled ? aws_cloudtrail.this[0].arn : null
}
