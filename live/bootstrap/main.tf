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
