locals {
  # The names live/bootstrap gives the state's bucket and KMS key alias, and the role OpenTofu reaches ncode-audit
  # through (ADR-1012); build/tests/cloudflare-root.tests.ps1 checks that they match.
  audit_access_role   = "OrganizationAccountAccessRole"
  state_bucket_prefix = "ncode-audit-tofu-state"
  state_key_alias     = "alias/ncode-audit-tofu-state"

  # The zones whose records the pipeline of live/mail manages (ADR-1019).
  mail_zones = toset(["ncodegroup.com", "ncodegroup.net"])

  # One token for each job of that pipeline, over those zones alone.
  pipeline_tokens = {
    mail-plan  = ["Zone Read", "DNS Read"]
    mail-apply = ["Zone Read", "DNS Write"]
  }

  zone_scope        = "com.cloudflare.api.account.zone"
  permission_groups = { for g in data.cloudflare_account_api_token_permission_groups_list.zone.result : g.name => g.id... }
  missing_groups    = setsubtract(flatten(values(local.pipeline_tokens)), keys(local.permission_groups))
}

resource "cloudflare_zone" "mail" {
  for_each = local.mail_zones

  account = {
    id = var.cloudflare_account_id
  }
  name = each.key
  type = "full"

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_zone_dnssec" "mail" {
  for_each = local.mail_zones

  zone_id = cloudflare_zone.mail[each.key].id
  status  = "active"
}

data "cloudflare_account_api_token_permission_groups_list" "zone" {
  account_id = var.cloudflare_account_id
  scope      = local.zone_scope
}

# An apply after this date makes new tokens. Those before it work for 30 days more.
resource "time_rotating" "pipeline_tokens" {
  rotation_days = 330
}

resource "cloudflare_account_token" "pipeline" {
  for_each = local.pipeline_tokens

  account_id = var.cloudflare_account_id
  name       = "ncode-pipeline-${each.key}"
  expires_on = timeadd(time_rotating.pipeline_tokens.rotation_rfc3339, "720h")

  policies = [
    {
      effect            = "allow"
      permission_groups = [for name in each.value : { id = local.permission_groups[name][0] }]
      resources         = jsonencode({ for zone in cloudflare_zone.mail : "${local.zone_scope}.${zone.id}" => "*" })
    },
  ]

  lifecycle {
    replace_triggered_by = [time_rotating.pipeline_tokens]

    precondition {
      condition     = length(local.missing_groups) == 0
      error_message = "Cloudflare has no permission named ${join(", ", local.missing_groups)}."
    }
  }
}

# live/bootstrap lets each job's role read its own path alone. The key is the one AWS manages for Parameter Store, which
# a role of the account reaches only through it.
#trivy:ignore:AWS-0098
resource "aws_ssm_parameter" "cloudflare_token" {
  for_each = local.pipeline_tokens

  name        = "/landing-zone/${each.key}/cloudflare-api-token"
  description = "Cloudflare API token of the pipeline job ${each.key}"
  type        = "SecureString"
  value       = cloudflare_account_token.pipeline[each.key].value
}
