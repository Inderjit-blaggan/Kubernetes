resource "aws_cloudtrail" "this" {
  count = var.enabled ? 1 : 0

  name                          = var.trail_name
  s3_bucket_name                = var.audit_bucket_name
  kms_key_id                    = var.audit_kms_key_arn
  is_multi_region_trail         = true
  is_organization_trail         = var.is_organization_trail
  include_global_service_events = true
  enable_log_file_validation    = true

  # Management events: who changed what in AWS (IAM, EKS, VPC, and so on)
  advanced_event_selector {
    name = "Management events"

    field_selector {
      field  = "eventCategory"
      equals = ["Management"]
    }
  }

  # Data events: every read and write of the Terraform state files
  advanced_event_selector {
    name = "Terraform state object events"

    field_selector {
      field  = "eventCategory"
      equals = ["Data"]
    }
    field_selector {
      field  = "resources.type"
      equals = ["AWS::S3::Object"]
    }
    field_selector {
      field       = "resources.ARN"
      starts_with = ["arn:aws:s3:::${var.state_bucket_name}/"]
    }
  }

  tags = var.tags

  lifecycle {
    precondition {
      condition     = !var.enabled || (var.audit_bucket_name != null && var.audit_kms_key_arn != null)
      error_message = "audit_bucket_name and audit_kms_key_arn are required when enabled."
    }
  }
}
