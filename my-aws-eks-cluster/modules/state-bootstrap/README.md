# state-bootstrap

Creates the Terraform state bucket for one account and region. Each account calls this module once, so every account has its own bucket, log bucket, and (optionally) KMS key.

Naming: `terraform-bootstrap-state-<account_id>-<product>-<envtype>-<region>`. S3 names are global, so the account ID keeps names unique. A precondition fails the plan if the credentials point at a different account, and another one fails if the name would exceed 63 characters.

Locking uses S3 native locking (`use_lockfile = true`), so there is no DynamoDB table. This needs Terraform 1.10 or later.

What it creates:
- State bucket: versioning, `BucketOwnerEnforced`, full public access block, `prevent_destroy`, server access logging, and noncurrent-version expiry.
- Encryption: AES256 by default, or a customer-managed KMS key with rotation (`encryption_mode = "KMS"`).
- Bucket policy: denies non-TLS requests. Denies writes and deletes to everyone except the Terraform role and the account root. Deny statements don't grant access, so humans need read permissions in their own identity policies.
- Access log bucket for the account, encrypted and public-blocked, with expiry.
- Optional break-glass alert: an EventBridge rule on `sts:AssumeRole` of the break-glass role, sent to an SNS topic. The topic policy must allow `events.amazonaws.com` to publish.

Inputs: see `variables.tf`. Outputs: `state_bucket`, `state_bucket_arn`, `kms_key_arn`, `access_log_bucket`, `lock_mechanism`.
