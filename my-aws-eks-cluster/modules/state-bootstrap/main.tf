data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  # Globally unique, because S3 bucket names are shared by all AWS accounts
  bucket_name     = "terraform-bootstrap-state-${var.aws_account_id}-${var.product}-${var.envtype}-${var.aws_region}"
  log_bucket_name = "terraform-bootstrap-logs-${var.aws_account_id}-${var.product}-${var.envtype}-${var.aws_region}"
  use_kms         = var.encryption_mode == "KMS"
  alerts_enabled  = var.break_glass_role_arn != null && var.alert_sns_topic_arn != null

  partition = data.aws_partition.current.partition
  root_arn  = "arn:${local.partition}:iam::${var.aws_account_id}:root"

  # Principals allowed to change state. Everyone else is denied by the bucket policy.
  state_writers = [var.terraform_role_arn, local.root_arn]
}

# ---------------------------------------------------------------------------
# Encryption key (KMS mode only)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "kms" {
  count = local.use_kms ? 1 : 0

  statement {
    sid       = "AccountAdministration"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = [local.root_arn]
    }
  }

  statement {
    sid = "StateReadWriteKeyUse"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = compact([var.terraform_role_arn, var.break_glass_role_arn])
    }
  }
}

resource "aws_kms_key" "state" {
  count = local.use_kms ? 1 : 0

  description             = "Terraform state encryption for ${local.bucket_name}"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms[0].json

  tags = merge(var.tags, { Name = "${local.bucket_name}-kms" })
}

resource "aws_kms_alias" "state" {
  count = local.use_kms ? 1 : 0

  name          = "alias/${local.bucket_name}"
  target_key_id = aws_kms_key.state[0].key_id
}

# ---------------------------------------------------------------------------
# State bucket
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "state" {
  bucket        = local.bucket_name
  force_destroy = false

  tags = merge(var.tags, { Name = local.bucket_name, Purpose = "terraform-state" })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = data.aws_caller_identity.current.account_id == var.aws_account_id
      error_message = "Wrong account: the credentials point at ${data.aws_caller_identity.current.account_id}, but aws_account_id is ${var.aws_account_id}."
    }

    precondition {
      condition     = length(local.bucket_name) <= 63
      error_message = "Bucket name ${local.bucket_name} is longer than 63 characters. Shorten product or envtype."
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = local.use_kms ? "aws:kms" : "AES256"
      kms_master_key_id = local.use_kms ? aws_kms_key.state[0].arn : null
    }
    bucket_key_enabled = local.use_kms
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

resource "aws_s3_bucket_logging" "state" {
  bucket        = aws_s3_bucket.state.id
  target_bucket = aws_s3_bucket.logs.id
  target_prefix = "state-access/"
}

# Only the Terraform role (and the root user as a lockout guard) can change state.
# Deny statements do not grant access; humans get read access through identity policies.
data "aws_iam_policy_document" "state" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "DenyStateWritesExceptTerraform"
    effect = "Deny"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = ["${aws_s3_bucket.state.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = local.state_writers
    }
  }

  statement {
    sid       = "DenyBucketDeletionExceptTerraform"
    effect    = "Deny"
    actions   = ["s3:DeleteBucket"]
    resources = [aws_s3_bucket.state.arn]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = local.state_writers
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state.json

  depends_on = [aws_s3_bucket_public_access_block.state]
}

# ---------------------------------------------------------------------------
# Per-account access log bucket
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "logs" {
  bucket        = local.log_bucket_name
  force_destroy = false

  tags = merge(var.tags, { Name = local.log_bucket_name, Purpose = "state-access-logs" })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = length(local.log_bucket_name) <= 63
      error_message = "Log bucket name ${local.log_bucket_name} is longer than 63 characters. Shorten product or envtype."
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket                  = aws_s3_bucket.logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    id     = "expire-access-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.access_log_retention_days
    }
  }
}

data "aws_iam_policy_document" "logs" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.logs.arn, "${aws_s3_bucket.logs.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Only S3 logging for this account's state bucket may write logs
  statement {
    sid       = "AllowS3ServerAccessLogs"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.aws_account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.state.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json

  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# ---------------------------------------------------------------------------
# Break-glass alert (only when both a break-glass role and a topic are set)
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "break_glass_assume" {
  count = local.alerts_enabled ? 1 : 0

  name        = "${local.bucket_name}-break-glass-assume"
  description = "Alert when the break-glass role is assumed (requires CloudTrail management events)"

  event_pattern = jsonencode({
    source        = ["aws.sts"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["AssumeRole"]
      requestParameters = {
        roleArn = [var.break_glass_role_arn]
      }
    }
  })

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "break_glass_assume" {
  count = local.alerts_enabled ? 1 : 0

  rule      = aws_cloudwatch_event_rule.break_glass_assume[0].name
  target_id = "sns-break-glass-alert"
  arn       = var.alert_sns_topic_arn
}
