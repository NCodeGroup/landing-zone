locals {
  # ADR-1006 decision 1: every account is named <organization>-<purpose>, and its IAM account alias is the same name.
  organization            = "ncode"
  management_account_name = "${local.organization}-mgmt"
  audit_account_name      = "${local.organization}-audit"
  identity_account_name   = "${local.organization}-identity"

  # The role AWS Organizations creates in each account it creates, which the audit and identity providers assume.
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

  # CloudTrail, for the organization trail; IAM Identity Center, which the owner enables by hand before the first
  # apply; and CloudFormation StackSets, for the bastion's roles in every member account, whose trusted access the
  # owner activates by hand before the first apply.
  aws_service_access_principals = ["cloudtrail.amazonaws.com", "member.org.stacksets.cloudformation.amazonaws.com", "sso.amazonaws.com"]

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

# The hosted platform's account, which identity-platform's own roots fill (ADR-1006 decision 4, ADR-1015).
resource "aws_organizations_account" "identity" {
  name      = local.identity_account_name
  email     = var.identity_root_email
  role_name = local.audit_access_role

  # AWS can't read back the role's name, so a change to it would replace the account.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }

  depends_on = [aws_organizations_organization.this]
}

resource "aws_iam_account_alias" "identity" {
  provider = aws.identity

  account_alias = local.identity_account_name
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

# The service control policies every member account gets, through the organization's root; none bounds the
# management account (ADR-1006 decision 5).
locals {
  # The role AWS IAM Identity Center makes in each account for the administrators' permission set.
  administrator_role_arn       = "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_${local.administrator_permission_set}_*"
  administrator_permission_set = "AdministratorAccess"
  administrator_policy_arn     = "arn:aws:iam::aws:policy/AdministratorAccess"

  allowed_regions = sort(distinct(concat([var.aws_region], var.additional_regions)))

  # AWS's example policy that denies Regions exempts these global services' actions.
  global_actions = [
    "a4b:*", "acm:*", "aws-marketplace-management:*", "aws-marketplace:*", "aws-portal:*", "budgets:*", "ce:*",
    "chime:*", "cloudfront:*", "config:*", "cur:*", "directconnect:*", "ec2:DescribeRegions",
    "ec2:DescribeTransitGateways", "ec2:DescribeVpnGateways", "fms:*", "globalaccelerator:*", "health:*", "iam:*",
    "importexport:*", "kms:*", "mobileanalytics:*", "networkmanager:*", "organizations:*", "pricing:*", "route53:*",
    "route53domains:*", "route53-recovery-cluster:*", "route53-recovery-control-config:*",
    "route53-recovery-readiness:*", "s3:GetAccountPublic*", "s3:ListAllMyBuckets", "s3:ListMultiRegionAccessPoints",
    "s3:PutAccountPublic*", "shield:*", "sts:*", "support:*", "trustedadvisor:*", "waf-regional:*", "waf:*",
    "wafv2:*", "wellarchitected:*",
  ]

  member_account_policies = {
    bastion = {
      description = "Deny the bastion's roles secret and sensitive values, and the revocation list to all but administrators"
      statements = concat(
        [
          for s in local.bastion_secret_statements : merge(s, {
            Sid       = "Bastion${s.Sid}"
            Condition = { ArnLike = { "aws:PrincipalArn" = local.bastion_principal_arns } }
          })
        ],
        [
          {
            Sid      = "DenyRevocationListChangesButByAdministrators"
            Effect   = "Deny"
            Action   = ["rolesanywhere:ImportCrl", "rolesanywhere:UpdateCrl"]
            Resource = "*"
            Condition = {
              ArnNotLike = { "aws:PrincipalArn" = local.administrator_role_arn }
            }
          },
        ],
      )
    }
    guardrails = {
      description = "Deny leaving the organization, the root user, IAM users and access keys, and trust anchor changes"
      statements = [
        {
          Sid      = "DenyLeavingTheOrganization"
          Effect   = "Deny"
          Action   = "organizations:LeaveOrganization"
          Resource = "*"
        },
        {
          Sid      = "DenyTheRootUser"
          Effect   = "Deny"
          Action   = "*"
          Resource = "*"
          Condition = {
            StringLike = { "aws:PrincipalArn" = "arn:aws:iam::*:root" }
          }
        },
        {
          Sid      = "DenyIamUsersAndAccessKeys"
          Effect   = "Deny"
          Action   = ["iam:CreateAccessKey", "iam:CreateUser"]
          Resource = "*"
        },
        {
          Sid    = "DenyTrustAnchorChangesButByAdministrators"
          Effect = "Deny"
          Action = [
            "rolesanywhere:CreateTrustAnchor",
            "rolesanywhere:DeleteTrustAnchor",
            "rolesanywhere:DisableTrustAnchor",
            "rolesanywhere:EnableTrustAnchor",
            "rolesanywhere:UpdateTrustAnchor",
          ]
          Resource = "*"
          Condition = {
            ArnNotLike = { "aws:PrincipalArn" = local.administrator_role_arn }
          }
        },
      ]
    }
    trail = {
      description = "Deny stopping, deleting or changing the organization trail and its bucket"
      statements = [
        {
          Sid      = "DenyTrailChanges"
          Effect   = "Deny"
          Action   = ["cloudtrail:DeleteTrail", "cloudtrail:PutEventSelectors", "cloudtrail:PutInsightSelectors", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail"]
          Resource = local.trail_arn
        },
        {
          Sid    = "DenyTrailBucketChangesButByThisRoot"
          Effect = "Deny"
          Action = [
            "s3:DeleteBucket",
            "s3:DeleteBucketPolicy",
            "s3:PutBucketAcl",
            "s3:PutBucketOwnershipControls",
            "s3:PutBucketPolicy",
            "s3:PutBucketPublicAccessBlock",
            "s3:PutBucketVersioning",
            "s3:PutEncryptionConfiguration",
            "s3:PutLifecycleConfiguration",
          ]
          Resource = local.trail_bucket_arn
          Condition = {
            ArnNotLike = { "aws:PrincipalArn" = "arn:aws:iam::${aws_organizations_account.audit.id}:role/${local.audit_access_role}" }
          }
        },
        {
          Sid      = "DenyTrailLogDeletion"
          Effect   = "Deny"
          Action   = ["s3:DeleteObject", "s3:DeleteObjectVersion"]
          Resource = "${local.trail_bucket_arn}/*"
        },
      ]
    }
    regions = {
      description = "Deny every action outside the Regions NCode Group uses, except the global services"
      statements = [
        {
          Sid       = "DenyOutsideTheRegionsInUse"
          Effect    = "Deny"
          NotAction = local.global_actions
          Resource  = "*"
          Condition = {
            StringNotEquals = { "aws:RequestedRegion" = local.allowed_regions }
          }
        },
      ]
    }
  }
}

resource "aws_organizations_policy" "member_accounts" {
  for_each = local.member_account_policies

  name        = "${local.organization}-${each.key}"
  description = each.value.description
  type        = "SERVICE_CONTROL_POLICY"
  content = jsonencode({
    Version   = "2012-10-17"
    Statement = each.value.statements
  })
}

resource "aws_organizations_policy_attachment" "member_accounts" {
  for_each = local.member_account_policies

  policy_id = aws_organizations_policy.member_accounts[each.key].id
  target_id = aws_organizations_organization.this.roots[0].id
}

# IAM Identity Center for the administrators (ADR-1005 decisions 1 to 3). The owner makes the instance, the group, the
# permission set and its assignment to ncode-mgmt by hand before the first apply, since every apply signs in through
# them; import blocks adopt them, and the root never creates them again.
data "aws_ssoadmin_instances" "this" {}

locals {
  sso_instance_arn  = one(data.aws_ssoadmin_instances.this.arns)
  identity_store_id = one(data.aws_ssoadmin_instances.this.identity_store_ids)

  # Each import block adopts its resource only while identity_center_import is set.
  identity_center_import = var.identity_center_import == null ? {} : { this = var.identity_center_import }

  # Every member account of the organization, by name, with its ID: the administrators' group is assigned to each
  # one with the permission set, so the access portal lists it (ADR-1012). An account that joins the organization
  # gets one more entry here.
  member_accounts = {
    (local.audit_account_name)    = aws_organizations_account.audit.id
    (local.identity_account_name) = aws_organizations_account.identity.id
  }
}

import {
  for_each = local.identity_center_import

  to = aws_identitystore_group.administrators
  id = "${each.value.identity_store_id}/${each.value.group_id}"
}

import {
  for_each = local.identity_center_import

  to = aws_ssoadmin_permission_set.administrators
  id = "${each.value.permission_set_arn},${each.value.instance_arn}"
}

import {
  for_each = local.identity_center_import

  to = aws_ssoadmin_managed_policy_attachment.administrators
  id = "${local.administrator_policy_arn},${each.value.permission_set_arn},${each.value.instance_arn}"
}

import {
  for_each = local.identity_center_import

  to = aws_ssoadmin_account_assignment.administrators_management
  id = "${each.value.group_id},GROUP,${var.management_account_id},AWS_ACCOUNT,${each.value.permission_set_arn},${each.value.instance_arn}"
}

resource "aws_identitystore_group" "administrators" {
  identity_store_id = local.identity_store_id
  display_name      = "administrators"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ssoadmin_permission_set" "administrators" {
  instance_arn     = local.sso_instance_arn
  name             = local.administrator_permission_set
  session_duration = "PT1H"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "administrators" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.administrators.arn
  managed_policy_arn = local.administrator_policy_arn

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ssoadmin_account_assignment" "administrators_management" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.administrators.arn
  principal_type     = "GROUP"
  principal_id       = aws_identitystore_group.administrators.group_id
  target_type        = "AWS_ACCOUNT"
  target_id          = var.management_account_id

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [aws_ssoadmin_managed_policy_attachment.administrators]
}

# The group's assignment to each member account, which only this root makes or removes, never the console. OpenTofu
# still reaches ncode-audit through OrganizationAccountAccessRole (ADR-1012).
resource "aws_ssoadmin_account_assignment" "administrators_member" {
  for_each = local.member_accounts

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.administrators.arn
  principal_type     = "GROUP"
  principal_id       = aws_identitystore_group.administrators.group_id
  target_type        = "AWS_ACCOUNT"
  target_id          = each.value

  depends_on = [aws_ssoadmin_managed_policy_attachment.administrators]
}

# The organization's one budget, in ncode-mgmt and over every account (ADR-1007 decisions 1, 3 and 4).
locals {
  aws_monthly_budget_usd = "20"
}

resource "aws_budgets_budget" "organization" {
  name         = "${local.organization}-organization"
  budget_type  = "COST"
  limit_amount = local.aws_monthly_budget_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}

# The bastion's identity in ncode-mgmt: an IAM Roles Anywhere trust anchor and profile, and a read-only and a change
# role that only the one client certificate the variables name can assume, with no IAM user and no access key
# (ADR-1011).
locals {
  bastion_name           = "${local.organization}-bastion"
  bastion_read_role      = "${local.bastion_name}-read"
  bastion_change_role    = "${local.bastion_name}-change"
  bastion_publisher_role = "${local.bastion_name}-crl-publisher"
  bastion_boundary       = "${local.bastion_name}-boundary"

  # Each role the change role creates lives under this path and carries the boundary.
  bastion_role_path = "/${local.bastion_name}/"

  # The bastion's own roles in every account, and each role the change role creates.
  bastion_principal_arns = [
    "arn:aws:iam::*:role/${local.bastion_name}-*",
    "arn:aws:iam::*:role${local.bastion_role_path}*",
  ]

  read_only_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"

  # Roles Anywhere's session tags and source identity pass on to each role the session assumes, so each hop allows both.
  bastion_assume_actions = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]

  # Secret and sensitive values stay out of the bastion's reach, but for the organization trail's logs (ADR-1011
  # decision 4). The service control policy ncode-bastion denies them in every member account, and the roles' own
  # policies in ncode-mgmt, which no service control policy bounds.
  bastion_secret_statements = [
    {
      Sid    = "DenySecretValues"
      Effect = "Deny"
      Action = [
        "secretsmanager:BatchGetSecretValue",
        "secretsmanager:GetSecretValue",
        "ssm:GetParameter",
        "ssm:GetParameterHistory",
        "ssm:GetParameters",
        "ssm:GetParametersByPath",
      ]
      Resource = "*"
    },
    {
      Sid         = "DenyDecryptingButWithTheTrailKey"
      Effect      = "Deny"
      Action      = ["kms:Decrypt", "kms:ReEncryptFrom"]
      NotResource = aws_kms_key.trail.arn
    },
    {
      Sid         = "DenyObjectContentsButTheTrailLogs"
      Effect      = "Deny"
      Action      = ["s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectVersionForReplication"]
      NotResource = "${local.trail_bucket_arn}/*"
    },
  ]

  bastion_trust_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "TrustTheBastionCertificate"
        Effect    = "Allow"
        Principal = { Service = "rolesanywhere.amazonaws.com" }
        Action    = local.bastion_assume_actions
        Condition = {
          ArnEquals    = { "aws:SourceArn" = aws_rolesanywhere_trust_anchor.bastion.arn }
          StringEquals = { "aws:PrincipalTag/x509Subject/CN" = var.bastion_certificate_cn }
        }
      },
    ]
  })
}

# Disabling the trust anchor cuts the bastion off at once, so an apply never turns it back on; the runbook does.
resource "aws_rolesanywhere_trust_anchor" "bastion" {
  name    = local.bastion_name
  enabled = true

  source {
    source_type = "CERTIFICATE_BUNDLE"

    source_data {
      x509_certificate_data = var.bastion_ca_certificate
    }
  }

  lifecycle {
    ignore_changes = [enabled]
  }
}

resource "aws_rolesanywhere_profile" "bastion" {
  name             = local.bastion_name
  enabled          = true
  duration_seconds = 3600
  role_arns        = [aws_iam_role.bastion_read.arn, aws_iam_role.bastion_change.arn]
}

resource "aws_iam_role" "bastion_read" {
  name                 = local.bastion_read_role
  description          = "The bastion's read-only access, in ncode-mgmt and through the role of the same name in every member account"
  assume_role_policy   = local.bastion_trust_policy
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "bastion_read" {
  role       = aws_iam_role.bastion_read.name
  policy_arn = local.read_only_policy_arn
}

resource "aws_iam_role_policy" "bastion_read" {
  name = local.bastion_read_role
  role = aws_iam_role.bastion_read.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid      = "AssumeTheReadRoleOfEachMemberAccount"
        Effect   = "Allow"
        Action   = local.bastion_assume_actions
        Resource = "arn:aws:iam::*:role/${local.bastion_read_role}"
      },
    ], local.bastion_secret_statements)
  })
}

# The change role holds no permission in ncode-mgmt, which runs no workload: it only reaches the change role of each
# workload account, which the guardrails bound.
resource "aws_iam_role" "bastion_change" {
  name                 = local.bastion_change_role
  description          = "The bastion's access to change infrastructure, through the role of the same name in each workload account"
  assume_role_policy   = local.bastion_trust_policy
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "bastion_change" {
  name = local.bastion_change_role
  role = aws_iam_role.bastion_change.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid      = "AssumeTheChangeRoleOfEachWorkloadAccount"
        Effect   = "Allow"
        Action   = local.bastion_assume_actions
        Resource = "arn:aws:iam::*:role/${local.bastion_change_role}"
      },
    ], local.bastion_secret_statements)
  })
}

# Imports and updates the certificate authority's revocation list for the trust anchor, and does nothing else; only
# the administrators, signed in through IAM Identity Center, assume it.
resource "aws_iam_role" "bastion_crl_publisher" {
  name                 = local.bastion_publisher_role
  description          = "Imports and updates the revocation list of the bastion's certificate authority"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "TrustTheAdministrators"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${var.management_account_id}:root" }
        Action    = "sts:AssumeRole"
        Condition = {
          ArnLike = { "aws:PrincipalArn" = "arn:aws:iam::${var.management_account_id}:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_${local.administrator_permission_set}_*" }
        }
      },
    ]
  })
}

# rolesanywhere:ImportCrl has no resource type, and no condition key that names the trust anchor, only the tags of
# the list it creates, which the caller chooses, so it takes every resource; ncode-mgmt holds one trust anchor.
#trivy:ignore:AWS-0057
resource "aws_iam_role_policy" "bastion_crl_publisher" {
  name = local.bastion_publisher_role
  role = aws_iam_role.bastion_crl_publisher.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ImportTheRevocationList"
        Effect   = "Allow"
        Action   = "rolesanywhere:ImportCrl"
        Resource = "*"
      },
      {
        Sid      = "UpdateTheRevocationList"
        Effect   = "Allow"
        Action   = "rolesanywhere:UpdateCrl"
        Resource = "arn:aws:rolesanywhere:${var.aws_region}:${var.management_account_id}:crl/*"
      },
    ]
  })
}

# The bastion's roles in every member account, through CloudFormation StackSets, which deploy them to each account of
# the organization's root and to each account that joins later (ADR-1011 decisions 2 and 3). StackSets can't deploy to
# the management account, which holds the roles above.
resource "aws_cloudformation_stack_set" "bastion_read" {
  name             = local.bastion_read_role
  description      = "The bastion's read-only role, in every member account"
  permission_model = "SERVICE_MANAGED"
  capabilities     = ["CAPABILITY_NAMED_IAM"]

  auto_deployment {
    enabled                          = true
    retain_stacks_on_account_removal = false
  }

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "The bastion's read-only role"
    Resources = {
      ReadRole = {
        Type = "AWS::IAM::Role"
        Properties = {
          RoleName           = local.bastion_read_role
          Description        = "The bastion's read-only access, from the role of the same name in ncode-mgmt"
          MaxSessionDuration = 3600
          AssumeRolePolicyDocument = {
            Version = "2012-10-17"
            Statement = [
              {
                Sid       = "TrustTheReadRoleOfTheManagementAccount"
                Effect    = "Allow"
                Principal = { AWS = "arn:aws:iam::${var.management_account_id}:role/${local.bastion_read_role}" }
                Action    = local.bastion_assume_actions
              },
            ]
          }
          ManagedPolicyArns = [local.read_only_policy_arn]
          Policies = [
            {
              PolicyName = "read-the-trail-logs"
              PolicyDocument = {
                Version = "2012-10-17"
                Statement = [
                  {
                    Sid      = "DecryptTheTrailLogs"
                    Effect   = "Allow"
                    Action   = "kms:Decrypt"
                    Resource = aws_kms_key.trail.arn
                  },
                ]
              }
            },
          ]
        }
      }
    }
  })

  # AWS sets no administration role for a service-managed stack set, and the provider would plan one each time.
  lifecycle {
    ignore_changes = [administration_role_arn]
  }

  depends_on = [aws_iam_role.bastion_read]
}

resource "aws_cloudformation_stack_set_instance" "bastion_read" {
  stack_set_name            = aws_cloudformation_stack_set.bastion_read.name
  stack_set_instance_region = var.aws_region

  deployment_targets {
    organizational_unit_ids = [aws_organizations_organization.this.roots[0].id]
  }
}

# The guardrails of the change role and of every role it creates: the permissions boundary each of them carries
# (ADR-1011 decision 5).
locals {
  bastion_guardrail_statements = [
    {
      Sid      = "AllowWithinTheGuardrails"
      Effect   = "Allow"
      Action   = "*"
      Resource = "*"
    },
    {
      Sid    = "DenyTheOrganizationIdentityCenterBillingAndBudgets"
      Effect = "Deny"
      Action = [
        "account:*", "aws-portal:*", "billing:*", "budgets:*", "ce:*", "cur:*", "identitystore:*", "invoicing:*",
        "organizations:*", "payments:*", "sso-directory:*", "sso:*", "tax:*",
      ]
      Resource = "*"
    },
    {
      Sid      = "DenyRolesAnywhere"
      Effect   = "Deny"
      Action   = "rolesanywhere:*"
      Resource = "*"
    },
    {
      Sid    = "DenyChangesToTheBastionRolesAndGuardrails"
      Effect = "Deny"
      Action = ["cloudformation:*", "iam:*"]
      Resource = [
        "arn:aws:cloudformation:*:*:stack/StackSet-${local.bastion_name}-*",
        "arn:aws:iam::*:policy/${local.bastion_boundary}",
        "arn:aws:iam::*:role/${local.bastion_change_role}",
        "arn:aws:iam::*:role/${local.bastion_read_role}",
      ]
    },
    {
      Sid      = "DenyIamUsersAndAccessKeys"
      Effect   = "Deny"
      Action   = ["iam:CreateAccessKey", "iam:CreateUser"]
      Resource = "*"
    },
    {
      Sid    = "DenyIdentityProviders"
      Effect = "Deny"
      Action = [
        "iam:AddClientIDToOpenIDConnectProvider", "iam:CreateOpenIDConnectProvider", "iam:CreateSAMLProvider",
        "iam:DeleteOpenIDConnectProvider", "iam:DeleteSAMLProvider", "iam:RemoveClientIDFromOpenIDConnectProvider",
        "iam:UpdateOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint", "iam:UpdateSAMLProvider",
      ]
      Resource = "*"
    },
    {
      Sid      = "DenyRolesWithoutTheBoundary"
      Effect   = "Deny"
      Action   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
      Resource = "*"
      Condition = {
        StringNotLike = { "iam:PermissionsBoundary" = "arn:aws:iam::*:policy/${local.bastion_boundary}" }
      }
    },
    {
      Sid      = "DenyRemovingTheBoundary"
      Effect   = "Deny"
      Action   = "iam:DeleteRolePermissionsBoundary"
      Resource = "*"
    },
    {
      Sid    = "DenyRoleChangesOutsideTheBastionPath"
      Effect = "Deny"
      Action = [
        "iam:AttachRolePolicy", "iam:CreateRole", "iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy",
        "iam:PassRole", "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy", "iam:TagRole", "iam:UntagRole",
        "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:UpdateRoleDescription",
      ]
      NotResource = "arn:aws:iam::*:role${local.bastion_role_path}*"
    },
    {
      Sid    = "DenyPolicyChangesOutsideTheBastionPath"
      Effect = "Deny"
      Action = [
        "iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion", "iam:SetDefaultPolicyVersion",
      ]
      NotResource = "arn:aws:iam::*:policy${local.bastion_role_path}*"
    },
    {
      Sid         = "DenyAssumingRolesOutsideTheBastionPath"
      Effect      = "Deny"
      Action      = "sts:AssumeRole"
      NotResource = "arn:aws:iam::*:role${local.bastion_role_path}*"
    },
    {
      Sid    = "DenyChangingSecretKeyAndBucketPolicies"
      Effect = "Deny"
      Action = [
        "kms:CreateGrant", "kms:PutKeyPolicy", "s3:DeleteBucketPolicy", "s3:PutAccessPointPolicy", "s3:PutBucketAcl",
        "s3:PutBucketPolicy", "s3:PutObjectAcl", "s3:PutObjectVersionAcl", "secretsmanager:DeleteResourcePolicy",
        "secretsmanager:PutResourcePolicy",
      ]
      Resource = "*"
    },
    {
      Sid    = "DenyTheLandingZoneStateAndTrail"
      Effect = "Deny"
      Action = ["cloudtrail:*", "kms:*", "s3:*"]
      Resource = [
        aws_kms_key.state.arn,
        aws_kms_key.trail.arn,
        aws_s3_bucket.state.arn,
        "${aws_s3_bucket.state.arn}/*",
        local.trail_arn,
        local.trail_bucket_arn,
        "${local.trail_bucket_arn}/*",
      ]
    },
  ]
}

# The change role and its boundary in each workload account: every member account but ncode-audit, where the
# template's condition leaves both out.
resource "aws_cloudformation_stack_set" "bastion_change" {
  name             = local.bastion_change_role
  description      = "The bastion's change role and its boundary, in every member account but ncode-audit"
  permission_model = "SERVICE_MANAGED"
  capabilities     = ["CAPABILITY_NAMED_IAM"]

  auto_deployment {
    enabled                          = true
    retain_stacks_on_account_removal = false
  }

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "The bastion's change role and its permissions boundary"
    Conditions = {
      IsAWorkloadAccount = { "Fn::Not" = [{ "Fn::Equals" = [{ Ref = "AWS::AccountId" }, aws_organizations_account.audit.id] }] }
    }
    Resources = {
      # A stack needs a resource, also in ncode-audit, where the condition leaves out the others.
      Placeholder = {
        Type = "AWS::CloudFormation::WaitConditionHandle"
      }
      Boundary = {
        Type      = "AWS::IAM::ManagedPolicy"
        Condition = "IsAWorkloadAccount"
        Properties = {
          ManagedPolicyName = local.bastion_boundary
          Description       = "The guardrails of the bastion's change role and of every role it creates"
          PolicyDocument = {
            Version   = "2012-10-17"
            Statement = local.bastion_guardrail_statements
          }
        }
      }
      ChangeRole = {
        Type      = "AWS::IAM::Role"
        Condition = "IsAWorkloadAccount"
        Properties = {
          RoleName           = local.bastion_change_role
          Description        = "The bastion's access to change infrastructure, from the role of the same name in ncode-mgmt"
          MaxSessionDuration = 3600
          AssumeRolePolicyDocument = {
            Version = "2012-10-17"
            Statement = [
              {
                Sid       = "TrustTheChangeRoleOfTheManagementAccount"
                Effect    = "Allow"
                Principal = { AWS = "arn:aws:iam::${var.management_account_id}:role/${local.bastion_change_role}" }
                Action    = local.bastion_assume_actions
              },
            ]
          }
          ManagedPolicyArns   = ["arn:aws:iam::aws:policy/AdministratorAccess"]
          PermissionsBoundary = { Ref = "Boundary" }
        }
      }
    }
  })

  # AWS sets no administration role for a service-managed stack set, and the provider would plan one each time.
  lifecycle {
    ignore_changes = [administration_role_arn]
  }

  depends_on = [aws_iam_role.bastion_change]
}

resource "aws_cloudformation_stack_set_instance" "bastion_change" {
  stack_set_name            = aws_cloudformation_stack_set.bastion_change.name
  stack_set_instance_region = var.aws_region

  deployment_targets {
    organizational_unit_ids = [aws_organizations_organization.this.roots[0].id]
  }
}

# The roles of each root that a GitHub Actions pipeline applies, in ncode-audit, which holds the state: one plans and one
# applies, and each trusts one GitHub environment alone (ADR-1016 decisions 4 to 6, ADR-1019). A root joins with one
# more entry in pipelines.
locals {
  pipelines = ["mail"]

  # GitHub's immutable subject names the owner and the repository by their public IDs too, so a repository made again
  # under the same name can't assume the roles. live/entra names the same one.
  github_issuer  = "token.actions.githubusercontent.com"
  github_subject = "repo:NCodeGroup@12114478/landing-zone@1519762915"

  pipeline_roles = merge([
    for root in local.pipelines : {
      "${root}-plan"  = { root = root, environment = "${root}-plan", applies = false }
      "${root}-apply" = { root = root, environment = root, applies = true }
    }
  ]...)
}

resource "aws_iam_openid_connect_provider" "github" {
  provider = aws.audit

  url            = "https://${local.github_issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "pipeline" {
  provider = aws.audit
  for_each = local.pipeline_roles

  name                 = "${local.organization}-pipeline-${each.key}"
  description          = "${each.value.applies ? "Applies" : "Plans"} live/${each.value.root} from the GitHub environment ${each.value.environment}"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "TrustOneGitHubEnvironment"
        Effect    = "Allow"
        Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.github_issuer}:aud" = "sts.amazonaws.com"
            "${local.github_issuer}:sub" = "${local.github_subject}:environment:${each.value.environment}"
          }
          # gh-<run ID>-<run attempt>, so CloudTrail ties each call to its run.
          StringLike = { "sts:RoleSessionName" = "gh-*-*" }
        }
      },
    ]
  })
}

resource "aws_iam_role_policy" "pipeline" {
  provider = aws.audit
  for_each = local.pipeline_roles

  name = aws_iam_role.pipeline[each.key].name
  role = aws_iam_role.pipeline[each.key].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid      = "FindTheState"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.state.arn
      },
      {
        Sid      = "ReadItsState"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.state.arn}/${each.value.root}/*"
      },
      {
        # A plan takes the lock too.
        Sid      = "LockItsState"
        Effect   = "Allow"
        Action   = ["s3:DeleteObject", "s3:PutObject"]
        Resource = "${aws_s3_bucket.state.arn}/${each.value.root}/*.tflock"
      },
      {
        Sid      = "UseTheStateKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = aws_kms_key.state.arn
      },
      {
        # The parameters use the key AWS manages for Parameter Store, which the account's roles reach through it.
        Sid      = "ReadItsOwnVendorTokens"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:aws:ssm:${var.aws_region}:${aws_organizations_account.audit.id}:parameter/landing-zone/${each.key}/*"
      },
      ], each.value.applies ? [
      {
        Sid      = "WriteItsState"
        Effect   = "Allow"
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.state.arn}/${each.value.root}/terraform.tfstate"
      },
    ] : [])
  })
}
