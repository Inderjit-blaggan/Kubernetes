# 00-audit (dev, disabled)

Optional CloudTrail trail for the account, including object-level events on the Terraform state bucket. It's disabled in dev (`enable_audit_trail = false`), so this layer creates nothing.

The full setup belongs in the organization's management account and a separate logging account:

1. In the logging account, run `modules/audit-log-bucket` with `enabled = true`, `bucket_name`, and `management_account_id`. Note its `bucket_name` and `kms_key_arn` outputs.
2. In the management account, run this layer with `enable_audit_trail = true`, `is_organization_trail = true`, and the bucket name and key ARN from step 1.

Run with the same `-var-file` flags as the other layers.
