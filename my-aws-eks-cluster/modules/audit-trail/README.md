# audit-trail

Creates a CloudTrail trail with management events and object-level (data) events for the Terraform state bucket. Off by default (`enabled = false`).

Run it in the account that owns the trail. For an organization trail, that is the AWS Organizations management account (`is_organization_trail = true`). Logs go to the audit bucket created by `audit-log-bucket` in the logging account.

Requirements when enabled: `audit_bucket_name` and `audit_kms_key_arn` from the logging account, and admin access to the management account.
