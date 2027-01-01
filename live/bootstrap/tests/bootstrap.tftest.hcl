# Mocked providers only: no test reaches AWS (the OpenTofu rules in .github/instructions/opentofu.instructions.md).
mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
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

override_resource {
  target = aws_organizations_account.audit
  values = {
    id = "222222222222"
  }
}

variables {
  management_account_id = "111111111111"
  aws_region            = "us-west-2"
  audit_root_email      = "owner+ncode-audit@example.com"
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
