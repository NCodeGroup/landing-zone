locals {
  # The names live/bootstrap gives the state's bucket and KMS key alias, and the role OpenTofu reaches ncode-audit
  # through (ADR-1012); build/tests/registrar-root.tests.ps1 checks that they match.
  audit_access_role   = "OrganizationAccountAccessRole"
  state_bucket_prefix = "ncode-audit-tofu-state"
  state_key_alias     = "alias/ncode-audit-tofu-state"

  # NCode Group's domains at Porkbun, the runbook's section 2 table: the nameservers each is delegated to and its DS
  # records, keyed by key tag. A domain joins with one more entry, and its nameservers and DS records change here when
  # its zone moves, as the runbook's section 3 says.
  domains = {
    "ncode.io" = {
      nameservers = ["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"]
      ds_records = {
        "2371" = { algorithm = 13, digest_type = 2, digest = "E82C2905DDA78FD1764500F399C209F8501CF71732A443701B89D1D9712AB4A3" }
      }
    }
    "nidentity.io" = {
      nameservers = ["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"]
      ds_records = {
        "2371" = { algorithm = 13, digest_type = 2, digest = "3911A55ADADBE62E045270D6BABB88E1AD1DFE563EA28880461C84E6AA828249" }
      }
    }
    "ncodegroup.com" = {
      nameservers = ["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"]
      ds_records = {
        "2371" = { algorithm = 13, digest_type = 2, digest = "A04E26236F588B8C314B20A449D752A4A176200A493DB1393AD5A1B73A107A97" }
      }
    }
    "ncodegroup.net" = {
      nameservers = ["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"]
      ds_records = {
        "2371" = { algorithm = 13, digest_type = 2, digest = "421629F67F1683734DFD2C363F1BB7C5E5F2B54902ECECAD65CA25D63B1F0D07" }
      }
    }
    "ncodeid.com" = {
      nameservers = ["curitiba.ns.porkbun.com", "fortaleza.ns.porkbun.com", "maceio.ns.porkbun.com", "salvador.ns.porkbun.com"]
      ds_records  = {}
    }
    "ncodeid.net" = {
      nameservers = ["curitiba.ns.porkbun.com", "fortaleza.ns.porkbun.com", "maceio.ns.porkbun.com", "salvador.ns.porkbun.com"]
      ds_records  = {}
    }
    "ncodeidentity.com" = {
      nameservers = ["curitiba.ns.porkbun.com", "fortaleza.ns.porkbun.com", "maceio.ns.porkbun.com", "salvador.ns.porkbun.com"]
      ds_records  = {}
    }
    "ncodeidentity.net" = {
      nameservers = ["curitiba.ns.porkbun.com", "fortaleza.ns.porkbun.com", "maceio.ns.porkbun.com", "salvador.ns.porkbun.com"]
      ds_records  = {}
    }
  }

  nameservers = { for domain, settings in local.domains : domain => settings.nameservers }

  # One entry per DS record, keyed <domain>:<key tag>, the ID the provider imports a DS record by.
  ds_records = merge([
    for domain, settings in local.domains : {
      for key_tag, ds in settings.ds_records : "${domain}:${key_tag}" => merge(ds, { domain = domain, key_tag = key_tag })
    }
  ]...)
}

# With TF_VAR_import_existing=true, the apply adopts what Porkbun holds and creates, changes and destroys nothing, as
# the runbook's section 8 says.
import {
  for_each = var.import_existing ? local.nameservers : {}

  to = porkbun_nameservers.this[each.key]
  id = each.key
}

import {
  for_each = var.import_existing ? local.ds_records : {}

  to = porkbun_dnssec_record.this[each.key]
  id = each.key
}

resource "porkbun_nameservers" "this" {
  for_each = local.nameservers

  domain      = each.key
  nameservers = each.value

  lifecycle {
    prevent_destroy = true
  }
}

# No prevent_destroy: the move of a zone to another DNS host removes its DS record first, as the runbook's section 3
# says.
resource "porkbun_dnssec_record" "this" {
  for_each = local.ds_records

  domain = each.value.domain
  ds_data = {
    key_tag     = each.value.key_tag
    algorithm   = each.value.algorithm
    digest_type = each.value.digest_type
    digest      = each.value.digest
  }
}
