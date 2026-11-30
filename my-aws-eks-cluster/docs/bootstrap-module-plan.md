# Plan: state bootstrap as a reusable module

Status: proposed, not applied. Nothing in `modules/` or `accounts/` changes until this plan is approved.

## 1. Recommendation

Yes. Make bootstrap a module, `modules/state-bootstrap`, and have each `accounts/<env>/us-east-1/00-bootstrap` layer call it with account-specific inputs.

Each account keeps its own state bucket, KMS key, and lock settings. That isolation is correct: a compromised or misconfigured dev account must not be able to touch prod state. The module removes the repetition, so every account gets the same hardened configuration and differences live only in tfvars.

## 2. Problems with the current bootstrap layer

- The bucket name `company-tfstate-dev-us-east-1` is not globally unique. S3 names are shared across all AWS accounts, so the first real apply would likely fail, and the name would not be safe to reuse across organizations.
- The layer has no KMS key. It uses AES256, so there is no key policy to restrict who can decrypt state, and no audit trail through CloudTrail on key use.
- No access logging, no lifecycle rule for old state versions, and no `BucketOwnerEnforced` ownership setting.
- The bucket policy denies insecure transport but does not restrict writes to the Terraform role.
- The layer uses a DynamoDB lock table. Terraform 1.10 and later support S3 native locking (`use_lockfile = true`), which removes the table. CI is pinned to 1.9.8, so it would need a bump.
- The bootstrap layer's own state is local and has no documented recovery path.
- `prevent_destroy` is set, which is correct, but the module cannot make it configurable. Teardown of an account therefore needs a deliberate code change, and that is intended.

## 3. Proposed module design

Path: `modules/state-bootstrap/`

Inputs:
- `aws_account_id` (string, validated as 12 digits). The module checks it against `data.aws_caller_identity` with a precondition, so a run against the wrong account fails before anything is created.
- `aws_region`
- `bucket_name` (default derived as `<org>-tfstate-<account_id>-<region>`, which is globally unique)
- `kms_deletion_window_days` (default 30)
- `noncurrent_version_retention_days` (default 90)
- `use_dynamodb_lock` (default false, so S3 native locking is used)
- `enable_replication` and `replica_region` (default off; on for prod only if the DR requirement is confirmed)
- `tags`

Resources:
- Customer-managed KMS key with rotation and an alias, with a key policy scoped to the account root and the Terraform role.
- S3 bucket with `BucketOwnerEnforced`, versioning, SSE-KMS with the key above and bucket key enabled, and a full public access block.
- Bucket policy: deny non-TLS requests, deny `s3:DeleteBucket`, and allow writes only to the Terraform role and the account root for break-glass access. Add an `aws:SourceAccount` condition.
- Lifecycle rule to expire noncurrent state versions after the retention period, and abort incomplete multipart uploads after 7 days.
- Access logging to a dedicated log bucket, which is itself encrypted, public-blocked, and versioned.
- Optional DynamoDB lock table, created only when `use_dynamodb_lock` is true.
- Optional replication configuration, created only when enabled.

Outputs: `state_bucket`, `state_bucket_arn`, `kms_key_arn`, `lock_table` (null when unused).

## 4. Layer after refactor

`accounts/<env>/us-east-1/00-bootstrap/main.tf` becomes a single module call that reads `account.tfvars` and `region.tfvars`. Each layer's `backend.hcl` is generated from the bootstrap outputs. The generator script used for the current layers is replaced by a documented copy step, so the names cannot drift.

Bucket names change from `company-tfstate-<env>-us-east-1` to a name that includes the account ID. The generated `backend.hcl` files and the README are updated to match.

## 5. Rollout

1. Approve the decisions in section 6.
2. Bump Terraform to at least 1.10 in `versions.tf` (all layers) and in the CI workflow. Validate the module locally, and add a `terraform test` file that uses a mocked provider to check the bucket, KMS, and policy settings.
3. Dev: run `terraform apply` on the bootstrap layer with local state. Copy the output names into `backend.hcl` for the other layers. Migrate the bootstrap state into its own bucket with `terraform init -migrate-state`, then delete the local state file.
4. Dev: run `plan` on `01-vpc`, `02-eks`, and `03-platform` against the new backend, and confirm no changes are unexpectedly planned.
5. Staging, then prod, each with a separate approval. Prod goes last and is applied by a human, not by CI.
6. Update the README and the CI validation matrix.

## 6. Decisions needed before applying

- Bucket naming: `<org>-tfstate-<account_id>-<region>` (recommended) or your existing naming standard. Confirm the org prefix.
- Encryption: customer-managed KMS key (recommended; auditable and restrictable) or the AWS-managed AES256 key (simpler, less control).
- Locking: S3 native locking with Terraform 1.10+ (recommended; no DynamoDB) or keep the DynamoDB table.
- Replication: needed for prod only, or none. If needed, specify the replica region.
- Log bucket: one per account (recommended) or one shared logging account.
- Break-glass: which principal besides the Terraform role may write to state, if any.

## 7. Risks and mitigations

- Bootstrap bootstraps itself: its state starts local. Mitigation: migrate it into its own bucket immediately, and keep a copy of the local state until the migration is verified.
- A wrong account apply: mitigated by the account ID precondition.
- Accidental state loss: mitigated by versioning, `prevent_destroy`, and the deny-delete policy.
- Cost: negligible. KMS charges per key and per request, and state volume is small.

## 8. Out of scope

Cross-account remote state reads (noted as a limitation in the root README), Atlantis, and the argocd and iam-pod-identity modules.

## 9. Decisions recorded

- Bucket name: `terraform-bootstrap-state-<account_id>-<product>-<envtype>`, e.g. `terraform-bootstrap-state-381203884180-eks-prod`. Lowercase, under 63 characters. Region is not in the name yet; see section 10.
- Encryption: pending final choice (AES256 or customer-managed KMS, see section 10).
- Locking: S3 native locking (`use_lockfile`), Terraform 1.10 or later. No DynamoDB table.
- Replication: deferred. Plan in section 11.
- Logging: one log bucket per account.
- Break-glass: pending, see section 12.

## 10. Encryption and naming notes

AES256 (SSE-S3) encrypts state at rest and is adequate for a small state volume. A customer-managed KMS key adds three things: key policies that restrict who can decrypt state, a CloudTrail record of every decrypt, and the ability to revoke access by disabling the key. For production accounts I recommend the KMS key. For dev, AES256 is acceptable.

Naming: the pattern has no region, so two regions in one account would collide. If you expect a second region later, add it as `terraform-bootstrap-state-<account_id>-<product>-<envtype>-<region>` now, since renaming a state bucket later is painful.

## 11. Replication plan (deferred)

Replication is useful for disaster recovery, but state restore is a manual step, so the value depends on how fast you need to recover. To enable it later:

1. Enable versioning on the source and destination buckets. It is already on for the source.
2. Create the destination bucket in a second region, in a different account if possible. A separate account protects state from a compromise in the primary account.
3. Create a destination KMS key if the source uses KMS. Replicated objects are re-encrypted with the destination key.
4. Create an IAM role that S3 can assume, with read permission on the source and replicate and encrypt permissions on the destination.
5. Add a replication configuration to the source bucket with delete-marker replication disabled, so an accidental delete is not copied.
6. Test a restore from the replica into a scratch directory before relying on it.

Make it a module input (`enable_replication`, `replica_region`, `replica_bucket_arn`) so it can be turned on for prod without code changes.

## 12. Break-glass: options for approval

Note first that anyone with IAM admin in the account can edit a bucket policy. A bucket policy is a guardrail against routine mistakes, not a hard barrier against an administrator.

Option A (recommended): Terraform role writes state. Humans get read-only access to state for debugging. A separate break-glass role requires MFA, has a session limit of about one hour, needs a second approver, and raises an alert in the security channel on every use. Deletes are denied to everyone except the account root, which is locked and never used.

Option B: Terraform role only, with no break-glass role. Recovery goes through the account administrators, who can restore versions. This is simpler but leaves no tracked emergency path.

Option C: Developers can write state from laptops in emergencies. Not recommended, because it bypasses review and lock discipline.

Best practices common to A and B: write access to state only through the CI or Atlantis role, which uses OIDC with no long-lived keys; deny `s3:DeleteObject` on state except for version cleanup; require TLS; keep CloudTrail data events for the state bucket on; and review who can assume the break-glass role every quarter.

## 13. Updated decisions

- Bucket name: `terraform-bootstrap-state-<account_id>-<product>-<envtype>-<region>`, with region `us-east-1` for the current accounts. Example: `terraform-bootstrap-state-381203884180-eks-prod-us-east-1`.
- Replication: deferred. Section 11 is kept for later.
- Break-glass: Option A. Only the Terraform role (CI or Atlantis, via OIDC) writes state. Humans get read-only access. A break-glass role requires MFA, expires after about one hour, needs a second approver, and alerts on every use. Deletes are blocked for everyone else.
- Encryption: still open. Section 10 has the trade-off.
