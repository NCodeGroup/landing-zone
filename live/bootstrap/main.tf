locals {
  # ADR-1006 decision 1: every account is named <organization>-<purpose>, and its IAM account alias is the same name.
  organization            = "ncode"
  management_account_name = "${local.organization}-mgmt"
  audit_account_name      = "${local.organization}-audit"

  # The role AWS Organizations creates in each account it creates, which the audit provider assumes.
  audit_access_role = "OrganizationAccountAccessRole"

  # The backend and the encryption block name the bucket and the key by these, so they stay plain strings.
  state_bucket_prefix = "ncode-audit-tofu-state"
  state_key_alias     = "alias/ncode-audit-tofu-state"

  tags = {
    source = "NCodeGroup/landing-zone/live/bootstrap"
  }
}

# The owner creates the organization by hand before the first apply, since IAM Identity Center, which the owner signs
# in through, needs it; the first apply adopts it.
import {
  for_each = var.organization_id == null ? toset([]) : toset([var.organization_id])

  to = aws_organizations_organization.this
  id = each.value
}

resource "aws_organizations_organization" "this" {
  feature_set = "ALL"

  # CloudTrail, for the organization trail, and IAM Identity Center, which the owner enables by hand before the first
  # apply.
  aws_service_access_principals = ["cloudtrail.amazonaws.com", "sso.amazonaws.com"]

  # ADR-1006 decision 5 bounds every member account with service control policies.
  enabled_policy_types = ["SERVICE_CONTROL_POLICY"]

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_account_alias" "management" {
  account_alias = local.management_account_name
}

resource "aws_organizations_account" "audit" {
  name      = local.audit_account_name
  email     = var.audit_root_email
  role_name = local.audit_access_role

  # AWS can't read back the role's name, so a change to it would replace the account.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }

  depends_on = [aws_organizations_organization.this]
}

resource "aws_iam_account_alias" "audit" {
  provider = aws.audit

  account_alias = local.audit_account_name

  lifecycle {
    precondition {
      condition     = var.audit_account_id == null || var.audit_account_id == aws_organizations_account.audit.id
      error_message = "audit_account_id must be the ID of the ncode-audit account this root created."
    }
  }
}

data "aws_iam_policy_document" "state_key" {
  statement {
    sid       = "EnableIamPolicies"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${aws_organizations_account.audit.id}:root"]
    }
  }
}

# Encrypts the state bucket's objects and, once the state is in the bucket, the state and plans themselves.
resource "aws_kms_key" "state" {
  provider = aws.audit

  description             = "Encrypts the landing zone's OpenTofu state and plans"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.state_key.json

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "state" {
  provider = aws.audit

  name          = local.state_key_alias
  target_key_id = aws_kms_key.state.key_id
}

# Access logs would need a bucket of their own; reading the state also needs kms:Decrypt on the state key, which
# CloudTrail records.
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "state" {
  provider = aws.audit

  bucket        = "${local.state_bucket_prefix}-${aws_organizations_account.audit.id}"
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.state.arn
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

data "aws_iam_policy_document" "state_bucket" {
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
}

resource "aws_s3_bucket_policy" "state" {
  provider = aws.audit

  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.state]
}

# The organization trail and its bucket and key in ncode-audit (ADR-1006 decision 3).
locals {
  trail_name       = "${local.organization}-organization"
  trail_arn        = "arn:aws:cloudtrail:${var.aws_region}:${var.management_account_id}:trail/${local.trail_name}"
  trail_bucket     = "${local.audit_account_name}-cloudtrail-${aws_organizations_account.audit.id}"
  trail_bucket_arn = "arn:aws:s3:::${local.trail_bucket}"
  trail_key_alias  = "alias/${local.audit_account_name}-cloudtrail"
}

resource "aws_kms_key" "trail" {
  provider = aws.audit

  description             = "Encrypts the organization trail's log files"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnableIamPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${aws_organizations_account.audit.id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowCloudTrailToEncryptLogs"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:GenerateDataKey*"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.trail_arn }
          StringLike   = { "kms:EncryptionContext:aws:cloudtrail:arn" = "arn:aws:cloudtrail:*:${var.management_account_id}:trail/*" }
        }
      },
      {
        Sid       = "AllowCloudTrailToDescribeTheKey"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.trail_arn }
        }
      },
    ]
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "trail" {
  provider = aws.audit

  name          = local.trail_key_alias
  target_key_id = aws_kms_key.trail.key_id
}

# Access logs would need a bucket of their own, and the trail already records every change to this bucket's settings.
#trivy:ignore:AWS-0089
#trivy:ignore:AWS-0163
resource "aws_s3_bucket" "trail" {
  provider = aws.audit

  bucket        = local.trail_bucket
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "trail" {
  provider = aws.audit

  bucket = aws_s3_bucket.trail.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "trail" {
  provider = aws.audit

  bucket = aws_s3_bucket.trail.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "trail" {
  provider = aws.audit

  bucket = aws_s3_bucket.trail.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "trail" {
  provider = aws.audit

  bucket = aws_s3_bucket.trail.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.trail.arn
    }

    bucket_key_enabled = true
  }
}

# Only CloudTrail writes to the bucket, and only for this trail (ADR-1006 decision 3).
resource "aws_s3_bucket_policy" "trail" {
  provider = aws.audit

  bucket = aws_s3_bucket.trail.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudTrailToCheckTheBucketAcl"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = local.trail_bucket_arn
        Condition = {
          StringEquals = { "aws:SourceArn" = local.trail_arn }
        }
      },
      {
        Sid       = "AllowCloudTrailToWriteLogs"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource = [
          "${local.trail_bucket_arn}/AWSLogs/${var.management_account_id}/*",
          "${local.trail_bucket_arn}/AWSLogs/${aws_organizations_organization.this.id}/*",
        ]
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.trail_arn
            "s3:x-amz-acl"  = "bucket-owner-full-control"
          }
        }
      },
      {
        Sid       = "DenyWritesNotByCloudTrail"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "${local.trail_bucket_arn}/*"
        Condition = {
          StringNotEquals = { "aws:PrincipalServiceName" = "cloudtrail.amazonaws.com" }
        }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [local.trail_bucket_arn, "${local.trail_bucket_arn}/*"]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.trail]
}

# Sending the trail to CloudWatch Logs too would cost a log group's ingestion for alerts nobody watches yet.
#trivy:ignore:AWS-0162
resource "aws_cloudtrail" "organization" {
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.trail.bucket
  kms_key_id                    = aws_kms_key.trail.arn
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [aws_s3_bucket_policy.trail, aws_organizations_organization.this]
}
