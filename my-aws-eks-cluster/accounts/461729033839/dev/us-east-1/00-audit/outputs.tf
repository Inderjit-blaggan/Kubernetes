output "trail_arn" {
  description = "Trail ARN, or null while disabled"
  value       = module.audit_trail.trail_arn
}
