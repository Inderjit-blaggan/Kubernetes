output "state_bucket" {
  value = module.state_bootstrap.state_bucket
}

output "kms_key_arn" {
  value = module.state_bootstrap.kms_key_arn
}

output "access_log_bucket" {
  value = module.state_bootstrap.access_log_bucket
}
