module "audit_trail" {
  source = "../../../../../modules/audit-trail"

  enabled               = var.enable_audit_trail
  trail_name            = var.trail_name
  is_organization_trail = var.is_organization_trail
  state_bucket_name     = var.state_bucket
  audit_bucket_name     = var.audit_bucket_name
  audit_kms_key_arn     = var.audit_kms_key_arn
  tags                  = var.tags
}
