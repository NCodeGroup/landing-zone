# Mocked providers only: no test reaches Cloudflare or AWS (the OpenTofu rules in
# .github/instructions/opentofu.instructions.md).
mock_provider "cloudflare" {
  mock_data "cloudflare_account_api_token_permission_groups_list" {
    defaults = {
      result = [
        { id = "zone-read", name = "Zone Read", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
        { id = "dns-read", name = "DNS Read", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
        { id = "dns-write", name = "DNS Write", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
        { id = "zone-write", name = "Zone Write", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
      ]
    }
  }
}

mock_provider "aws" {}

mock_provider "time" {
  mock_resource "time_rotating" {
    defaults = {
      rotation_rfc3339 = "2027-11-28T00:00:00Z"
    }
  }
}

override_resource {
  target = cloudflare_zone.mail["ncodegroup.com"]
  values = {
    id = "zone-com"
  }
}

override_resource {
  target = cloudflare_zone.mail["ncodegroup.net"]
  values = {
    id = "zone-net"
  }
}

variables {
  audit_account_id      = "222222222222"
  aws_region            = "us-west-2"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
}

run "holds_the_mail_zones" {
  command = plan

  assert {
    condition     = sort(keys(cloudflare_zone.mail)) == tolist(["ncodegroup.com", "ncodegroup.net"]) && alltrue([for zone in cloudflare_zone.mail : zone.type == "full" && zone.account.id == var.cloudflare_account_id])
    error_message = "The root must hold the two mail domains as full zones of NCode Group's account."
  }

  assert {
    condition     = sort(keys(cloudflare_zone_dnssec.mail)) == sort(keys(cloudflare_zone.mail)) && alltrue([for dnssec in cloudflare_zone_dnssec.mail : dnssec.status == "active"])
    error_message = "Each zone must be signed."
  }
}

run "gives_each_pipeline_job_a_token" {
  command = plan

  assert {
    condition = { for name, token in cloudflare_account_token.pipeline : name => [for group in token.policies[0].permission_groups : group.id] } == {
      mail-apply = ["zone-read", "dns-write"]
      mail-plan  = ["zone-read", "dns-read"]
    }
    error_message = "The job that plans must only read the zones' records, and the one that applies change them, and nothing else."
  }

  assert {
    condition = alltrue([
      for token in cloudflare_account_token.pipeline :
      length(token.policies) == 1 && jsondecode(token.policies[0].resources) == {
        "com.cloudflare.api.account.zone.zone-com" = "*"
        "com.cloudflare.api.account.zone.zone-net" = "*"
      }
    ])
    error_message = "Each token must reach the two mail zones and no other."
  }

  assert {
    condition     = alltrue([for token in cloudflare_account_token.pipeline : token.expires_on == "2027-12-28T00:00:00Z"])
    error_message = "Each token must expire 30 days after its rotation date."
  }

  assert {
    condition     = { for name, parameter in aws_ssm_parameter.cloudflare_token : name => parameter.name } == { mail-apply = "/landing-zone/mail-apply/cloudflare-api-token", mail-plan = "/landing-zone/mail-plan/cloudflare-api-token" }
    error_message = "Each token must be stored under its own job's path, which that job's role alone reads."
  }

  assert {
    condition     = alltrue([for parameter in aws_ssm_parameter.cloudflare_token : parameter.type == "SecureString"])
    error_message = "Each token must be stored encrypted."
  }
}

run "stops_when_cloudflare_renames_a_permission" {
  command = plan

  override_data {
    target = data.cloudflare_account_api_token_permission_groups_list.zone
    values = {
      result = [
        { id = "zone-read", name = "Zone Read", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
        { id = "dns-read", name = "DNS Read", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
        { id = "dns-write", name = "DNS Records Write", scopes = ["com.cloudflare.api.account.zone"], category = "dns_and_zones", is_selectable = true },
      ]
    }
  }

  expect_failures = [cloudflare_account_token.pipeline]
}

run "rejects_a_malformed_cloudflare_account_id" {
  command = plan

  variables {
    cloudflare_account_id = "0123456789abcdef"
  }

  expect_failures = [var.cloudflare_account_id]
}

run "rejects_a_malformed_audit_account_id" {
  command = plan

  variables {
    audit_account_id = "12345"
  }

  expect_failures = [var.audit_account_id]
}

run "rejects_a_malformed_aws_region" {
  command = plan

  variables {
    aws_region = "west"
  }

  expect_failures = [var.aws_region]
}
