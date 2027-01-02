# Mocked providers only: no test reaches AWS (the OpenTofu rules in .github/instructions/opentofu.instructions.md).
mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_data "aws_ssoadmin_instances" {
    defaults = {
      arns               = ["arn:aws:sso:::instance/ssoins-1111111111111111"]
      identity_store_ids = ["d-1111111111"]
    }
  }

  mock_resource "aws_ssoadmin_permission_set" {
    defaults = {
      arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111"
    }
  }

  mock_resource "aws_identitystore_group" {
    defaults = {
      group_id = "11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_rolesanywhere_trust_anchor" {
    defaults = {
      arn = "arn:aws:rolesanywhere:us-west-2:111111111111:trust-anchor/11111111-2222-3333-4444-555555555555"
    }
  }
}

mock_provider "aws" {
  alias = "audit"

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:us-west-2:222222222222:key/11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::ncode-audit-tofu-state-222222222222"
    }
  }
}

mock_provider "aws" {
  alias = "identity"
}

override_resource {
  target = aws_organizations_account.audit
  values = {
    id = "222222222222"
  }
}

override_resource {
  target = aws_organizations_account.identity
  values = {
    id = "444444444444"
  }
}

override_resource {
  target = aws_organizations_organization.this
  values = {
    id = "o-exampleorg1"
    roots = [{
      arn          = "arn:aws:organizations::111111111111:root/o-exampleorg1/r-exam"
      id           = "r-exam"
      name         = "Root"
      policy_types = []
    }]
  }
}

override_resource {
  target = aws_iam_role.bastion_read
  values = {
    arn = "arn:aws:iam::111111111111:role/ncode-bastion-read"
  }
}

override_resource {
  target = aws_iam_role.bastion_change
  values = {
    arn = "arn:aws:iam::111111111111:role/ncode-bastion-change"
  }
}

override_resource {
  target = aws_kms_key.trail
  values = {
    arn = "arn:aws:kms:us-west-2:222222222222:key/66666666-7777-8888-9999-000000000000"
  }
}

variables {
  management_account_id = "111111111111"
  aws_region            = "us-west-2"
  audit_root_email      = "owner+ncode-audit@example.com"
  identity_root_email   = "owner+ncode-identity@example.com"
  budget_alert_email    = "owner+ncode-budget@example.com"

  # Placeholders: the real certificate and common name come from the environment (ADR-1011).
  bastion_ca_certificate = "-----BEGIN CERTIFICATE-----\nplaceholder\n-----END CERTIFICATE-----\n"
  bastion_certificate_cn = "bastion.example"
}

run "account_names" {
  command = plan

  assert {
    condition     = aws_organizations_account.audit.name == "ncode-audit"
    error_message = "The audit account must be named ncode-audit (ADR-1006 decision 1)."
  }

  assert {
    condition     = aws_iam_account_alias.audit.account_alias == "ncode-audit"
    error_message = "The audit account's IAM account alias must be ncode-audit (ADR-1006 decision 1)."
  }

  assert {
    condition     = aws_organizations_account.identity.name == "ncode-identity"
    error_message = "The platform's account must be named ncode-identity (ADR-1006 decisions 1 and 4)."
  }

  assert {
    condition     = aws_iam_account_alias.identity.account_alias == "ncode-identity"
    error_message = "The platform account's IAM account alias must be ncode-identity (ADR-1006 decision 1)."
  }

  assert {
    condition     = aws_iam_account_alias.management.account_alias == "ncode-mgmt"
    error_message = "The management account's IAM account alias must be ncode-mgmt (ADR-1006 decision 1)."
  }

  assert {
    condition     = aws_organizations_organization.this.feature_set == "ALL"
    error_message = "The organization must have all features, which service control policies need."
  }

  assert {
    condition     = contains(aws_organizations_organization.this.enabled_policy_types, "SERVICE_CONTROL_POLICY")
    error_message = "The organization must enable service control policies (ADR-1006 decision 5)."
  }
}

run "audit_root_email_is_a_sub_address" {
  command = plan

  variables {
    audit_root_email = "owner@example.com"
  }

  expect_failures = [var.audit_root_email]
}

run "identity_root_email_rejects_another_accounts_sub_address" {
  command = plan

  variables {
    identity_root_email = "owner+ncode-audit@example.com"
  }

  expect_failures = [var.identity_root_email]
}

run "management_account_id_is_an_account_id" {
  command = plan

  variables {
    management_account_id = "11111111111"
  }

  expect_failures = [var.management_account_id]
}

run "aws_region_is_a_region_code" {
  command = plan

  variables {
    aws_region = "us-west-2a"
  }

  expect_failures = [var.aws_region]
}

run "organization_id_is_an_organizations_id" {
  command = plan

  variables {
    organization_id = "o-short"
  }

  expect_failures = [var.organization_id]
}

run "audit_account_id_is_an_account_id" {
  command = plan

  variables {
    audit_account_id = "22222222222"
  }

  expect_failures = [var.audit_account_id]
}

run "state_passphrase_of_31_characters_is_too_short" {
  command = plan

  variables {
    state_passphrase = "0123456789012345678901234567890"
  }

  expect_failures = [var.state_passphrase]
}

run "state_passphrase_of_32_characters_is_enough" {
  command = plan

  variables {
    state_passphrase = "01234567890123456789012345678901"
  }
}

run "state_bucket" {
  command = plan

  assert {
    condition     = aws_s3_bucket.state.bucket == "ncode-audit-tofu-state-222222222222"
    error_message = "The state bucket's name must be the one the backend block builds from audit_account_id."
  }

  assert {
    condition     = aws_s3_bucket.state.force_destroy == false
    error_message = "The state bucket must never be force-destroyed."
  }

  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "The state bucket must keep every version of the state."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "The state bucket must block every kind of public access."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.state.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "The state bucket must disable ACLs."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "The state bucket must encrypt its objects with KMS."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == aws_kms_key.state.arn
    error_message = "The state bucket must encrypt its objects with the state key."
  }
}

run "state_key" {
  command = plan

  assert {
    condition     = aws_kms_key.state.enable_key_rotation == true
    error_message = "The state key must rotate."
  }

  assert {
    condition     = aws_kms_key.state.deletion_window_in_days == 30
    error_message = "The state key must wait 30 days before deletion."
  }

  assert {
    condition     = aws_kms_alias.state.name == "alias/ncode-audit-tofu-state"
    error_message = "The state key's alias must be the one the encryption block's aws_kms key provider names."
  }
}

run "audit_account_id_matches_the_account" {
  command = plan

  variables {
    audit_account_id = "333333333333"
  }

  expect_failures = [aws_iam_account_alias.audit]
}

run "organization_trail" {
  command = plan

  assert {
    condition     = contains(aws_organizations_organization.this.aws_service_access_principals, "cloudtrail.amazonaws.com")
    error_message = "The organization must trust CloudTrail, which an organization trail needs."
  }

  assert {
    condition = alltrue([
      aws_cloudtrail.organization.name == "ncode-organization",
      aws_cloudtrail.organization.is_organization_trail,
      aws_cloudtrail.organization.is_multi_region_trail,
      aws_cloudtrail.organization.include_global_service_events,
      aws_cloudtrail.organization.enable_log_file_validation,
    ])
    error_message = "The trail must be the organization's, in every Region, with global service events and log file validation (ADR-1006 decision 3)."
  }

  assert {
    condition = alltrue([
      one(aws_cloudtrail.organization.event_selector).read_write_type == "All",
      one(aws_cloudtrail.organization.event_selector).include_management_events,
      length(one(aws_cloudtrail.organization.event_selector).data_resource) == 0,
    ])
    error_message = "The trail must record every management event and no data event (ADR-1006 decision 3)."
  }

  assert {
    condition     = aws_cloudtrail.organization.s3_bucket_name == "ncode-audit-cloudtrail-222222222222"
    error_message = "The trail must deliver to the bucket in ncode-audit."
  }

  assert {
    condition     = aws_cloudtrail.organization.kms_key_id == aws_kms_key.trail.arn
    error_message = "The trail must encrypt its log files with the trail key."
  }

  assert {
    condition     = aws_kms_key.trail.enable_key_rotation && aws_kms_alias.trail.name == "alias/ncode-audit-cloudtrail"
    error_message = "The trail key must rotate and be named alias/ncode-audit-cloudtrail."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.trail.policy).Statement :
      s.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:us-west-2:111111111111:trail/ncode-organization"
      if try(s.Principal.Service, "") == "cloudtrail.amazonaws.com"
    ])
    error_message = "The trail key must let CloudTrail use it only for the organization trail."
  }
}

run "trail_bucket" {
  command = plan

  assert {
    condition     = aws_s3_bucket.trail.bucket == "ncode-audit-cloudtrail-222222222222" && aws_s3_bucket.trail.force_destroy == false
    error_message = "The trail bucket must be named for ncode-audit and never be force-destroyed."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.trail.block_public_acls,
      aws_s3_bucket_public_access_block.trail.block_public_policy,
      aws_s3_bucket_public_access_block.trail.ignore_public_acls,
      aws_s3_bucket_public_access_block.trail.restrict_public_buckets,
      aws_s3_bucket_ownership_controls.trail.rule[0].object_ownership == "BucketOwnerEnforced",
      aws_s3_bucket_versioning.trail.versioning_configuration[0].status == "Enabled",
    ])
    error_message = "The trail bucket must block public access, disable ACLs and keep every version."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.trail.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == aws_kms_key.trail.arn
    error_message = "The trail bucket must encrypt its objects with the trail key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Principal == { Service = "cloudtrail.amazonaws.com" } && s.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:us-west-2:111111111111:trail/ncode-organization"
      if s.Effect == "Allow"
    ])
    error_message = "The trail bucket must allow only CloudTrail, and only for the organization trail."
  }

  assert {
    condition = toset(one([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement : s.Resource if s.Sid == "AllowCloudTrailToWriteLogs"
      ])) == toset([
      "arn:aws:s3:::ncode-audit-cloudtrail-222222222222/AWSLogs/111111111111/*",
      "arn:aws:s3:::ncode-audit-cloudtrail-222222222222/AWSLogs/o-exampleorg1/*",
    ])
    error_message = "CloudTrail must write only under the management account's and the organization's AWSLogs prefixes."
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Deny" && s.Action == "s3:PutObject" && s.Condition.StringNotEquals["aws:PrincipalServiceName"] == "cloudtrail.amazonaws.com"
    ])
    error_message = "The trail bucket must deny every write not made by CloudTrail."
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Deny" && s.Action == "s3:*" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "The trail bucket must refuse requests made without TLS."
  }
}

run "service_control_policies" {
  command = plan

  variables {
    additional_regions = ["eu-central-1"]
  }

  assert {
    condition     = toset(keys(aws_organizations_policy.member_accounts)) == toset(["bastion", "guardrails", "regions", "trail"])
    error_message = "The organization must have the bastion, guardrails, regions and trail service control policies."
  }

  assert {
    condition = alltrue([
      for p in aws_organizations_policy.member_accounts : p.type == "SERVICE_CONTROL_POLICY"
    ])
    error_message = "Each policy must be a service control policy."
  }

  assert {
    condition = alltrue([
      for a in aws_organizations_policy_attachment.member_accounts : a.target_id == "r-exam"
    ]) && length(aws_organizations_policy_attachment.member_accounts) == 4
    error_message = "Each policy must be attached to the organization's root, which bounds every member account (ADR-1006 decision 5)."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["guardrails"].content).Statement : s.Action if s.Sid == "DenyLeavingTheOrganization"
    ]) == "organizations:LeaveOrganization"
    error_message = "A policy must deny leaving the organization."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["guardrails"].content).Statement :
      s.Action == "*" && s.Condition.StringLike["aws:PrincipalArn"] == "arn:aws:iam::*:root" if s.Sid == "DenyTheRootUser"
    ])
    error_message = "A policy must deny the root user every action."
  }

  assert {
    condition = toset(one([
      for s in jsondecode(aws_organizations_policy.member_accounts["guardrails"].content).Statement : s.Action if s.Sid == "DenyIamUsersAndAccessKeys"
    ])) == toset(["iam:CreateAccessKey", "iam:CreateUser"])
    error_message = "A policy must deny creating an IAM user or an access key."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["guardrails"].content).Statement :
      toset(s.Action) == toset(["rolesanywhere:CreateTrustAnchor", "rolesanywhere:DeleteTrustAnchor", "rolesanywhere:DisableTrustAnchor", "rolesanywhere:EnableTrustAnchor", "rolesanywhere:UpdateTrustAnchor"])
      && s.Condition.ArnNotLike["aws:PrincipalArn"] == "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*"
      if s.Sid == "DenyTrustAnchorChangesButByAdministrators"
    ])
    error_message = "A policy must deny trust anchor changes to every principal but the administrators' role."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["trail"].content).Statement :
      s.Resource == "arn:aws:cloudtrail:us-west-2:111111111111:trail/ncode-organization" && toset(s.Action) == toset(["cloudtrail:DeleteTrail", "cloudtrail:PutEventSelectors", "cloudtrail:PutInsightSelectors", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail"])
      if s.Sid == "DenyTrailChanges"
    ])
    error_message = "A policy must deny stopping, deleting or changing the organization trail."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["trail"].content).Statement :
      s.Resource == "arn:aws:s3:::ncode-audit-cloudtrail-222222222222" && toset(s.Action) == toset(["s3:DeleteBucket", "s3:DeleteBucketPolicy", "s3:PutBucketAcl", "s3:PutBucketOwnershipControls", "s3:PutBucketPolicy", "s3:PutBucketPublicAccessBlock", "s3:PutBucketVersioning", "s3:PutEncryptionConfiguration", "s3:PutLifecycleConfiguration"])
      && s.Condition.ArnNotLike["aws:PrincipalArn"] == "arn:aws:iam::222222222222:role/OrganizationAccountAccessRole"
      if s.Sid == "DenyTrailBucketChangesButByThisRoot"
    ])
    error_message = "A policy must deny deleting or changing the trail bucket to every principal but ncode-audit's role this root applies through (ADR-1010)."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["trail"].content).Statement :
      s.Resource == "arn:aws:s3:::ncode-audit-cloudtrail-222222222222/*" && toset(s.Action) == toset(["s3:DeleteObject", "s3:DeleteObjectVersion"])
      if s.Sid == "DenyTrailLogDeletion"
    ])
    error_message = "A policy must deny deleting the trail's log files."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["regions"].content).Statement :
      s.Condition.StringNotEquals["aws:RequestedRegion"] == ["eu-central-1", "us-west-2"] && toset(s.NotAction) == toset([
        "a4b:*", "acm:*", "aws-marketplace-management:*", "aws-marketplace:*", "aws-portal:*", "budgets:*", "ce:*",
        "chime:*", "cloudfront:*", "config:*", "cur:*", "directconnect:*", "ec2:DescribeRegions",
        "ec2:DescribeTransitGateways", "ec2:DescribeVpnGateways", "fms:*", "globalaccelerator:*", "health:*", "iam:*",
        "importexport:*", "kms:*", "mobileanalytics:*", "networkmanager:*", "organizations:*", "pricing:*", "route53:*",
        "route53domains:*", "route53-recovery-cluster:*", "route53-recovery-control-config:*",
        "route53-recovery-readiness:*", "s3:GetAccountPublic*", "s3:ListAllMyBuckets", "s3:ListMultiRegionAccessPoints",
        "s3:PutAccountPublic*", "shield:*", "sts:*", "support:*", "trustedadvisor:*", "waf-regional:*", "waf:*",
        "wafv2:*", "wellarchitected:*",
      ])
      if s.Sid == "DenyOutsideTheRegionsInUse"
    ])
    error_message = "A policy must deny every action outside aws_region and additional_regions, except the global services."
  }
}

run "additional_regions_are_region_codes" {
  command = plan

  variables {
    additional_regions = ["eu-central-1a"]
  }

  expect_failures = [var.additional_regions]
}

run "administrators" {
  command = plan

  assert {
    condition     = aws_identitystore_group.administrators.display_name == "administrators" && aws_identitystore_group.administrators.identity_store_id == "d-1111111111"
    error_message = "The administrators' group must be named administrators, in the instance's identity store (ADR-1005 decision 2)."
  }

  assert {
    condition = alltrue([
      aws_ssoadmin_permission_set.administrators.name == "AdministratorAccess",
      aws_ssoadmin_permission_set.administrators.session_duration == "PT1H",
      aws_ssoadmin_permission_set.administrators.instance_arn == "arn:aws:sso:::instance/ssoins-1111111111111111",
    ])
    error_message = "The permission set must be AdministratorAccess, with one-hour sessions (ADR-1009 decision 4)."
  }

  assert {
    condition     = aws_ssoadmin_managed_policy_attachment.administrators.managed_policy_arn == "arn:aws:iam::aws:policy/AdministratorAccess"
    error_message = "The permission set must grant AWS's managed policy AdministratorAccess."
  }

  assert {
    condition = alltrue([
      aws_ssoadmin_account_assignment.administrators_management.principal_type == "GROUP",
      aws_ssoadmin_account_assignment.administrators_management.principal_id == aws_identitystore_group.administrators.group_id,
      aws_ssoadmin_account_assignment.administrators_management.target_type == "AWS_ACCOUNT",
      aws_ssoadmin_account_assignment.administrators_management.target_id == "111111111111",
      aws_ssoadmin_account_assignment.administrators_management.permission_set_arn == aws_ssoadmin_permission_set.administrators.arn,
    ])
    error_message = "The administrators' group must be assigned to ncode-mgmt with the permission set."
  }
}

run "administrators_member_accounts" {
  command = plan

  assert {
    condition     = toset(keys(aws_ssoadmin_account_assignment.administrators_member)) == toset(["ncode-audit", "ncode-identity"])
    error_message = "The administrators' group must be assigned to each member account, ncode-audit and ncode-identity (ADR-1012)."
  }

  assert {
    condition = alltrue([
      for a in values(aws_ssoadmin_account_assignment.administrators_member) : alltrue([
        a.instance_arn == "arn:aws:sso:::instance/ssoins-1111111111111111",
        a.principal_type == "GROUP",
        a.principal_id == aws_identitystore_group.administrators.group_id,
        a.target_type == "AWS_ACCOUNT",
        a.permission_set_arn == aws_ssoadmin_permission_set.administrators.arn,
      ])
    ])
    error_message = "Each member account's assignment must give the administrators' group the permission set (ADR-1012)."
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.administrators_member["ncode-audit"].target_id == "222222222222"
    error_message = "The administrators' group must be assigned to ncode-audit by its account ID."
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.administrators_member["ncode-identity"].target_id == "444444444444"
    error_message = "The administrators' group must be assigned to ncode-identity by its account ID."
  }
}

run "identity_center_import_holds_identity_center_ids" {
  command = plan

  variables {
    identity_center_import = {
      instance_arn       = "arn:aws:sso:::instance/ssoins-1111111111111111"
      identity_store_id  = "d-1111111111"
      group_id           = "not-a-group-id"
      permission_set_arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111"
    }
  }

  expect_failures = [var.identity_center_import]
}

run "identity_center_import_refuses_a_bad_instance_arn" {
  command = plan

  variables {
    identity_center_import = {
      instance_arn       = "arn:aws:sso:::instance/ssoins-111"
      identity_store_id  = "d-1111111111"
      group_id           = "11111111-2222-3333-4444-555555555555"
      permission_set_arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111"
    }
  }

  expect_failures = [var.identity_center_import]
}

run "identity_center_import_refuses_a_bad_identity_store_id" {
  command = plan

  variables {
    identity_center_import = {
      instance_arn       = "arn:aws:sso:::instance/ssoins-1111111111111111"
      identity_store_id  = "d-111111111"
      group_id           = "11111111-2222-3333-4444-555555555555"
      permission_set_arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111"
    }
  }

  expect_failures = [var.identity_center_import]
}

run "identity_center_import_refuses_a_bad_permission_set_arn" {
  command = plan

  variables {
    identity_center_import = {
      instance_arn       = "arn:aws:sso:::instance/ssoins-1111111111111111"
      identity_store_id  = "d-1111111111"
      group_id           = "11111111-2222-3333-4444-555555555555"
      permission_set_arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-111"
    }
  }

  expect_failures = [var.identity_center_import]
}

run "organization_budget" {
  command = plan

  assert {
    condition = alltrue([
      aws_budgets_budget.organization.budget_type == "COST",
      aws_budgets_budget.organization.time_unit == "MONTHLY",
      aws_budgets_budget.organization.limit_unit == "USD",
      tonumber(aws_budgets_budget.organization.limit_amount) == 20,
      length(aws_budgets_budget.organization.cost_filter) == 0,
    ])
    error_message = "The budget must be one monthly cost budget of 20 USD over the whole organization (ADR-1007 decisions 1 and 3)."
  }

  assert {
    condition = toset([
      for n in aws_budgets_budget.organization.notification : n.notification_type
      if n.comparison_operator == "GREATER_THAN" && n.threshold == 100 && n.threshold_type == "PERCENTAGE"
    ]) == toset(["ACTUAL", "FORECASTED"])
    error_message = "The budget must alert when actual spend and when forecast spend pass the amount (ADR-1007 decision 1)."
  }

  assert {
    condition = alltrue([
      for n in aws_budgets_budget.organization.notification :
      nonsensitive(n.subscriber_email_addresses == toset(["owner+ncode-budget@example.com"])) && try(length(n.subscriber_sns_topic_arns), 0) == 0
    ])
    error_message = "Each alert must go to budget_alert_email alone (ADR-1007 decision 4)."
  }
}

run "budget_alert_email_is_a_sub_address" {
  command = plan

  variables {
    budget_alert_email = "owner@example.com"
  }

  expect_failures = [var.budget_alert_email]
}

run "budget_alert_email_is_off_ncode_groups_domains" {
  command = plan

  variables {
    budget_alert_email = "owner+ncode-budget@ncode.io"
  }

  expect_failures = [var.budget_alert_email]
}

run "bastion_ca_certificate_is_one_pem_certificate" {
  command = plan

  variables {
    bastion_ca_certificate = "placeholder"
  }

  expect_failures = [var.bastion_ca_certificate]
}

run "bastion_ca_certificate_refuses_text_before_the_certificate" {
  command = plan

  variables {
    bastion_ca_certificate = "subject=placeholder\n-----BEGIN CERTIFICATE-----\nplaceholder\n-----END CERTIFICATE-----\n"
  }

  expect_failures = [var.bastion_ca_certificate]
}

run "bastion_ca_certificate_refuses_text_after_the_certificate" {
  command = plan

  variables {
    bastion_ca_certificate = "-----BEGIN CERTIFICATE-----\nplaceholder\n-----END CERTIFICATE-----\nplaceholder\n"
  }

  expect_failures = [var.bastion_ca_certificate]
}

run "bastion_ca_certificate_refuses_a_certificate_without_its_end_line" {
  command = plan

  variables {
    bastion_ca_certificate = "-----BEGIN CERTIFICATE-----\nplaceholder\n"
  }

  expect_failures = [var.bastion_ca_certificate]
}

run "bastion_ca_certificate_refuses_two_certificates" {
  command = plan

  variables {
    bastion_ca_certificate = "-----BEGIN CERTIFICATE-----\nplaceholder\n-----END CERTIFICATE-----\n-----BEGIN CERTIFICATE-----\nplaceholder\n-----END CERTIFICATE-----\n"
  }

  expect_failures = [var.bastion_ca_certificate]
}

run "bastion_certificate_cn_has_no_wildcard" {
  command = plan

  variables {
    bastion_certificate_cn = "*.example"
  }

  expect_failures = [var.bastion_certificate_cn]
}

run "bastion_certificate_cn_may_be_an_email_address" {
  command = plan

  variables {
    bastion_certificate_cn = "bastion@example.com"
  }

  assert {
    condition     = jsondecode(aws_iam_role.bastion_read.assume_role_policy).Statement[0].Condition.StringEquals["aws:PrincipalTag/x509Subject/CN"] == "bastion@example.com"
    error_message = "The bastion's roles must trust the certificate whose common name is the email address given."
  }
}

run "bastion_certificate_cn_of_64_characters_is_enough" {
  command = plan

  variables {
    bastion_certificate_cn = "0123456789012345678901234567890123456789012345678901234567890123"
  }
}

run "bastion_certificate_cn_of_65_characters_is_too_long" {
  command = plan

  variables {
    bastion_certificate_cn = "01234567890123456789012345678901234567890123456789012345678901234"
  }

  expect_failures = [var.bastion_certificate_cn]
}

run "bastion_certificate_cn_starts_with_a_letter_or_a_digit" {
  command = plan

  variables {
    bastion_certificate_cn = "-bastion.example"
  }

  expect_failures = [var.bastion_certificate_cn]
}

run "bastion_identity" {
  command = plan

  assert {
    condition = alltrue([
      aws_rolesanywhere_trust_anchor.bastion.name == "ncode-bastion",
      aws_rolesanywhere_trust_anchor.bastion.enabled,
      one(aws_rolesanywhere_trust_anchor.bastion.source).source_type == "CERTIFICATE_BUNDLE",
      one(one(aws_rolesanywhere_trust_anchor.bastion.source).source_data).x509_certificate_data == var.bastion_ca_certificate,
    ])
    error_message = "The trust anchor must trust the certificate authority bastion_ca_certificate holds (ADR-1011 decision 1)."
  }

  assert {
    condition = alltrue([
      aws_rolesanywhere_profile.bastion.enabled,
      aws_rolesanywhere_profile.bastion.duration_seconds == 3600,
      toset(aws_rolesanywhere_profile.bastion.role_arns) == toset([aws_iam_role.bastion_read.arn, aws_iam_role.bastion_change.arn]),
    ])
    error_message = "The profile must hand out one-hour sessions of the read-only and the change role alone."
  }

  assert {
    condition = alltrue([
      for role in [aws_iam_role.bastion_read, aws_iam_role.bastion_change] :
      length(jsondecode(role.assume_role_policy).Statement) == 1 && alltrue([
        for s in jsondecode(role.assume_role_policy).Statement :
        s.Effect == "Allow"
        && s.Principal == { Service = "rolesanywhere.amazonaws.com" }
        && toset(s.Action) == toset(["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"])
        && s.Condition.ArnEquals["aws:SourceArn"] == aws_rolesanywhere_trust_anchor.bastion.arn
        && s.Condition.StringEquals["aws:PrincipalTag/x509Subject/CN"] == "bastion.example"
      ])
    ])
    error_message = "Both bastion roles must trust only the one client certificate, through the trust anchor (ADR-1011 decision 1)."
  }

  assert {
    condition = alltrue([
      aws_iam_role.bastion_read.name == "ncode-bastion-read",
      aws_iam_role_policy_attachment.bastion_read.role == "ncode-bastion-read",
      aws_iam_role_policy_attachment.bastion_read.policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess",
      [
        for s in jsondecode(aws_iam_role_policy.bastion_read.policy).Statement : s if s.Effect == "Allow"
        ] == [{
          Sid      = "AssumeTheReadRoleOfEachMemberAccount"
          Effect   = "Allow"
          Action   = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]
          Resource = "arn:aws:iam::*:role/ncode-bastion-read"
      }],
    ])
    error_message = "The read-only role must hold AWS's ReadOnlyAccess and may only assume the read-only role of each member account (ADR-1011 decision 2)."
  }

  assert {
    condition = alltrue([
      aws_iam_role.bastion_change.name == "ncode-bastion-change",
      [
        for s in jsondecode(aws_iam_role_policy.bastion_change.policy).Statement : s if s.Effect == "Allow"
        ] == [{
          Sid      = "AssumeTheChangeRoleOfEachWorkloadAccount"
          Effect   = "Allow"
          Action   = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]
          Resource = "arn:aws:iam::*:role/ncode-bastion-change"
      }],
    ])
    error_message = "The change role may do nothing in ncode-mgmt but assume the change role of each workload account (ADR-1011 decision 3)."
  }

  assert {
    condition = alltrue([
      for p in [aws_iam_role_policy.bastion_read.policy, aws_iam_role_policy.bastion_change.policy] :
      toset([for s in jsondecode(p).Statement : s.Sid if s.Effect == "Deny"]) == toset(["DenySecretValues", "DenyDecryptingButWithTheTrailKey", "DenyObjectContentsButTheTrailLogs"])
    ])
    error_message = "Both bastion roles must be denied secret and sensitive values in ncode-mgmt, which no service control policy bounds (ADR-1011 decision 4)."
  }

  assert {
    condition     = one(jsondecode(aws_iam_role.bastion_crl_publisher.assume_role_policy).Statement).Condition.ArnLike["aws:PrincipalArn"] == "arn:aws:iam::111111111111:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*"
    error_message = "Only the administrators' IAM Identity Center role may assume the revocation list's publisher role (ADR-1011 decision 6)."
  }

  assert {
    condition = jsondecode(aws_iam_role_policy.bastion_crl_publisher.policy).Statement == [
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
        Resource = "arn:aws:rolesanywhere:us-west-2:111111111111:crl/*"
      },
    ]
    error_message = "The publisher role may import and update the revocation list and do nothing else (ADR-1011 decision 6)."
  }
}

run "bastion_member_read_roles" {
  command = plan

  assert {
    condition     = contains(aws_organizations_organization.this.aws_service_access_principals, "member.org.stacksets.cloudformation.amazonaws.com")
    error_message = "The organization must trust CloudFormation StackSets, which deploy the bastion's roles to every member account."
  }

  assert {
    condition = alltrue([
      aws_cloudformation_stack_set.bastion_read.permission_model == "SERVICE_MANAGED",
      one(aws_cloudformation_stack_set.bastion_read.auto_deployment).enabled,
      one(aws_cloudformation_stack_set_instance.bastion_read.deployment_targets).organizational_unit_ids == toset(["r-exam"]),
    ])
    error_message = "The read-only stack set must deploy to every account of the organization's root, and to each account that joins later (ADR-1011 decision 2)."
  }

  assert {
    condition = alltrue([
      jsondecode(aws_cloudformation_stack_set.bastion_read.template_body).Resources.ReadRole.Properties.RoleName == "ncode-bastion-read",
      jsondecode(aws_cloudformation_stack_set.bastion_read.template_body).Resources.ReadRole.Properties.AssumeRolePolicyDocument.Statement == [{
        Sid       = "TrustTheReadRoleOfTheManagementAccount"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::111111111111:role/ncode-bastion-read" }
        Action    = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]
      }],
      try(jsondecode(aws_cloudformation_stack_set.bastion_read.template_body).Resources.ReadRole.Condition, null) == null,
    ])
    error_message = "Every member account, ncode-audit included, must hold the read-only role, trusted by ncode-mgmt's role of its name alone (ADR-1011 decision 2)."
  }

  assert {
    condition = alltrue([
      jsondecode(aws_cloudformation_stack_set.bastion_read.template_body).Resources.ReadRole.Properties.ManagedPolicyArns == ["arn:aws:iam::aws:policy/ReadOnlyAccess"],
      one(jsondecode(aws_cloudformation_stack_set.bastion_read.template_body).Resources.ReadRole.Properties.Policies).PolicyDocument.Statement == [{
        Sid      = "DecryptTheTrailLogs"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:us-west-2:222222222222:key/66666666-7777-8888-9999-000000000000"
      }],
    ])
    error_message = "The read-only role of a member account must change nothing: AWS's ReadOnlyAccess and decrypting the trail's logs alone."
  }
}

run "bastion_member_change_roles" {
  command = plan

  assert {
    condition = alltrue([
      aws_cloudformation_stack_set.bastion_change.permission_model == "SERVICE_MANAGED",
      one(aws_cloudformation_stack_set.bastion_change.auto_deployment).enabled,
      one(aws_cloudformation_stack_set_instance.bastion_change.deployment_targets).organizational_unit_ids == toset(["r-exam"]),
    ])
    error_message = "The change stack set must deploy to every account of the organization's root, and to each account that joins later (ADR-1011 decision 3)."
  }

  assert {
    condition = alltrue([
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.ChangeRole.Properties.RoleName == "ncode-bastion-change",
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.ChangeRole.Properties.AssumeRolePolicyDocument.Statement == [{
        Sid       = "TrustTheChangeRoleOfTheManagementAccount"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::111111111111:role/ncode-bastion-change" }
        Action    = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]
      }],
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.ChangeRole.Properties.PermissionsBoundary == { Ref = "Boundary" },
    ])
    error_message = "The change role of a workload account must be trusted by ncode-mgmt's role of its name alone and carry the bastion's boundary (ADR-1011 decisions 3 and 5)."
  }

  assert {
    condition = alltrue([
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Conditions.IsAWorkloadAccount == { "Fn::Not" = [{ "Fn::Equals" = [{ Ref = "AWS::AccountId" }, "222222222222"] }] },
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.ChangeRole.Condition == "IsAWorkloadAccount",
      jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Condition == "IsAWorkloadAccount",
    ])
    error_message = "ncode-audit must have no change role and no boundary (ADR-1011 decision 3)."
  }
}

run "bastion_guardrails" {
  command = plan

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset([
        "account:*", "aws-portal:*", "billing:*", "budgets:*", "ce:*", "cur:*", "identitystore:*", "invoicing:*",
        "organizations:*", "payments:*", "sso-directory:*", "sso:*", "tax:*",
      ]) && s.Resource == "*"
      if s.Sid == "DenyTheOrganizationIdentityCenterBillingAndBudgets"
    ])
    error_message = "The guardrails must deny changes to the organization, its accounts and policies, IAM Identity Center, billing and budgets."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && s.Action == "rolesanywhere:*" && s.Resource == "*" if s.Sid == "DenyRolesAnywhere"
      ]) && one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["cloudformation:*", "iam:*"]) && toset(s.Resource) == toset([
        "arn:aws:cloudformation:*:*:stack/StackSet-ncode-bastion-*",
        "arn:aws:iam::*:policy/ncode-bastion-boundary",
        "arn:aws:iam::*:role/ncode-bastion-change",
        "arn:aws:iam::*:role/ncode-bastion-read",
      ])
      if s.Sid == "DenyChangesToTheBastionRolesAndGuardrails"
    ])
    error_message = "The guardrails must deny changes to the trust anchor, the profile, the bastion roles, their stacks and the boundary."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["iam:CreateAccessKey", "iam:CreateUser"]) if s.Sid == "DenyIamUsersAndAccessKeys"
      ]) && one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["iam:CreateRole", "iam:PutRolePermissionsBoundary"])
      && s.Condition.StringNotLike["iam:PermissionsBoundary"] == "arn:aws:iam::*:policy/ncode-bastion-boundary"
      if s.Sid == "DenyRolesWithoutTheBoundary"
      ]) && one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && s.Action == "iam:DeleteRolePermissionsBoundary" if s.Sid == "DenyRemovingTheBoundary"
    ])
    error_message = "The guardrails must deny IAM users and access keys, and any role without the bastion's boundary."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset([
        "iam:AddClientIDToOpenIDConnectProvider", "iam:CreateOpenIDConnectProvider", "iam:CreateSAMLProvider",
        "iam:DeleteOpenIDConnectProvider", "iam:DeleteSAMLProvider", "iam:RemoveClientIDFromOpenIDConnectProvider",
        "iam:UpdateOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint", "iam:UpdateSAMLProvider",
      ]) && s.Resource == "*"
      if s.Sid == "DenyIdentityProviders"
    ])
    error_message = "The guardrails must deny creating, changing or deleting an IAM OIDC or SAML identity provider."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset([
        "iam:AttachRolePolicy", "iam:CreateRole", "iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy",
        "iam:PassRole", "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy", "iam:TagRole", "iam:UntagRole",
        "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:UpdateRoleDescription",
      ]) && s.NotResource == "arn:aws:iam::*:role/ncode-bastion/*"
      if s.Sid == "DenyRoleChangesOutsideTheBastionPath"
      ]) && one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && s.Action == "sts:AssumeRole" && s.NotResource == "arn:aws:iam::*:role/ncode-bastion/*"
      if s.Sid == "DenyAssumingRolesOutsideTheBastionPath"
    ])
    error_message = "The guardrails must deny assuming, passing or changing any role but those under the bastion's path, OrganizationAccountAccessRole and the administrators' roles among them."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset([
        "iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion", "iam:SetDefaultPolicyVersion",
      ]) && s.NotResource == "arn:aws:iam::*:policy/ncode-bastion/*"
      if s.Sid == "DenyPolicyChangesOutsideTheBastionPath"
    ])
    error_message = "The guardrails must deny changing or deleting any managed policy but those under the bastion's path."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset([
        "kms:CreateGrant", "kms:PutKeyPolicy", "s3:DeleteBucketPolicy", "s3:PutAccessPointPolicy", "s3:PutBucketAcl",
        "s3:PutBucketPolicy", "s3:PutObjectAcl", "s3:PutObjectVersionAcl", "secretsmanager:DeleteResourcePolicy",
        "secretsmanager:PutResourcePolicy",
      ])
      if s.Sid == "DenyChangingSecretKeyAndBucketPolicies"
    ])
    error_message = "The guardrails must deny changing a secret's, a key's or a bucket's own policy or grants."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_cloudformation_stack_set.bastion_change.template_body).Resources.Boundary.Properties.PolicyDocument.Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["cloudtrail:*", "kms:*", "s3:*"]) && toset(s.Resource) == toset([
        "arn:aws:kms:us-west-2:222222222222:key/11111111-2222-3333-4444-555555555555",
        "arn:aws:kms:us-west-2:222222222222:key/66666666-7777-8888-9999-000000000000",
        "arn:aws:s3:::ncode-audit-tofu-state-222222222222",
        "arn:aws:s3:::ncode-audit-tofu-state-222222222222/*",
        "arn:aws:cloudtrail:us-west-2:111111111111:trail/ncode-organization",
        "arn:aws:s3:::ncode-audit-cloudtrail-222222222222",
        "arn:aws:s3:::ncode-audit-cloudtrail-222222222222/*",
      ])
      if s.Sid == "DenyTheLandingZoneStateAndTrail"
    ])
    error_message = "The guardrails must deny the landing zone's state and its key, and the organization trail and its bucket and key."
  }
}

run "bastion_secrets" {
  command = plan

  assert {
    condition = alltrue([
      for s in jsondecode(aws_organizations_policy.member_accounts["bastion"].content).Statement :
      s.Condition.ArnLike["aws:PrincipalArn"] == ["arn:aws:iam::*:role/ncode-bastion-*", "arn:aws:iam::*:role/ncode-bastion/*"]
      if startswith(s.Sid, "BastionDeny")
    ])
    error_message = "The denial of secret values must bound the bastion's roles and the roles the change role creates alone, so the administrators can still read them (ADR-1011 decision 4)."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["bastion"].content).Statement :
      s.Effect == "Deny" && s.Resource == "*" && toset(s.Action) == toset([
        "secretsmanager:BatchGetSecretValue", "secretsmanager:GetSecretValue", "ssm:GetParameter", "ssm:GetParameterHistory",
        "ssm:GetParameters", "ssm:GetParametersByPath",
      ])
      if s.Sid == "BastionDenySecretValues"
    ])
    error_message = "A policy must deny the bastion's roles the values in Secrets Manager and SSM Parameter Store."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["bastion"].content).Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["kms:Decrypt", "kms:ReEncryptFrom"])
      && s.NotResource == "arn:aws:kms:us-west-2:222222222222:key/66666666-7777-8888-9999-000000000000"
      if s.Sid == "BastionDenyDecryptingButWithTheTrailKey"
    ])
    error_message = "A policy must deny the bastion's roles decrypting with any KMS key but the trail's."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["bastion"].content).Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectVersionForReplication"])
      && s.NotResource == "arn:aws:s3:::ncode-audit-cloudtrail-222222222222/*"
      if s.Sid == "BastionDenyObjectContentsButTheTrailLogs"
    ])
    error_message = "A policy must deny the bastion's roles the contents of every S3 object but the trail's logs."
  }

  assert {
    condition = one([
      for s in jsondecode(aws_organizations_policy.member_accounts["bastion"].content).Statement :
      s.Effect == "Deny" && toset(s.Action) == toset(["rolesanywhere:ImportCrl", "rolesanywhere:UpdateCrl"])
      && s.Condition.ArnNotLike["aws:PrincipalArn"] == "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*"
      if s.Sid == "DenyRevocationListChangesButByAdministrators"
    ])
    error_message = "A policy must deny importing or updating a revocation list to every principal but the administrators' role (ADR-1011 decision 6)."
  }
}

run "pipeline_roles" {
  command = plan

  assert {
    condition     = { for name, role in aws_iam_role.pipeline : name => role.name } == { mail-apply = "ncode-pipeline-mail-apply", mail-plan = "ncode-pipeline-mail-plan" }
    error_message = "The mail root must have one role that plans and one that applies."
  }

  assert {
    condition = alltrue([
      for name, environment in { mail-plan = "mail-plan", mail-apply = "mail" } :
      jsondecode(aws_iam_role.pipeline[name].assume_role_policy).Statement[*].Condition == [{
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:NCodeGroup@12114478/landing-zone@1519762915:environment:${environment}"
        }
        StringLike = { "sts:RoleSessionName" = "gh-*-*" }
      }]
    ])
    error_message = "Each pipeline role must trust its own GitHub environment of this repository and nothing else."
  }

  assert {
    condition     = aws_iam_openid_connect_provider.github.url == "https://token.actions.githubusercontent.com" && toset(aws_iam_openid_connect_provider.github.client_id_list) == toset(["sts.amazonaws.com"])
    error_message = "The identity provider must be GitHub Actions', for AWS's token service alone."
  }
}

run "pipeline_role_policies" {
  command = plan

  override_resource {
    target = aws_s3_bucket.state
    values = {
      arn = "arn:aws:s3:::ncode-audit-tofu-state-222222222222"
    }
  }

  assert {
    condition = {
      for s in jsondecode(aws_iam_role_policy.pipeline["mail-plan"].policy).Statement : s.Sid => [flatten([s.Action]), s.Resource]
      } == {
      FindTheState           = [["s3:ListBucket"], "arn:aws:s3:::ncode-audit-tofu-state-222222222222"]
      ReadItsState           = [["s3:GetObject"], "arn:aws:s3:::ncode-audit-tofu-state-222222222222/mail/*"]
      LockItsState           = [["s3:DeleteObject", "s3:PutObject"], "arn:aws:s3:::ncode-audit-tofu-state-222222222222/mail/*.tflock"]
      UseTheStateKey         = [["kms:Decrypt", "kms:GenerateDataKey"], "arn:aws:kms:us-west-2:222222222222:key/11111111-2222-3333-4444-555555555555"]
      ReadItsOwnVendorTokens = [["ssm:GetParameter"], "arn:aws:ssm:us-west-2:222222222222:parameter/landing-zone/mail-plan/*"]
    }
    error_message = "The role that plans must only read its root's state and its own tokens, lock the state and use the state key."
  }

  assert {
    condition = {
      for s in jsondecode(aws_iam_role_policy.pipeline["mail-apply"].policy).Statement : s.Sid => s.Resource if contains(["WriteItsState", "ReadItsOwnVendorTokens"], s.Sid)
      } == {
      WriteItsState          = "arn:aws:s3:::ncode-audit-tofu-state-222222222222/mail/terraform.tfstate"
      ReadItsOwnVendorTokens = "arn:aws:ssm:us-west-2:222222222222:parameter/landing-zone/mail-apply/*"
    }
    error_message = "The role that applies must write its own root's state alone, and read its own tokens alone."
  }

  assert {
    condition     = length(jsondecode(aws_iam_role_policy.pipeline["mail-apply"].policy).Statement) == 6
    error_message = "The role that applies must have the planning role's permissions and the write to its state, and no more."
  }
}
