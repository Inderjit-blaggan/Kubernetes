module "state_bootstrap" {
  source = "../../../../../modules/state-bootstrap"

  aws_account_id                    = var.aws_account_id
  aws_region                        = var.aws_region
  product                           = var.product
  envtype                           = var.environment
  terraform_role_arn                = "arn:aws:iam::${var.aws_account_id}:role/${var.terraform_role_name}"
  break_glass_role_arn              = var.break_glass_role_arn
  alert_sns_topic_arn               = var.alert_sns_topic_arn
  encryption_mode                   = var.encryption_mode
  kms_deletion_window_days          = var.kms_deletion_window_days
  noncurrent_version_retention_days = var.noncurrent_version_retention_days
  access_log_retention_days         = var.access_log_retention_days
  tags                              = var.tags
}
