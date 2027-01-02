locals {
  # The names live/bootstrap gives the state's bucket and KMS key alias; build/tests/mail-root.tests.ps1 checks that they
  # match.
  state_bucket_prefix = "ncode-audit-tofu-state"
  state_key_alias     = "alias/ncode-audit-tofu-state"

  # The zones live/cloudflare makes.
  domains = toset(["ncodegroup.com", "ncodegroup.net"])

  # What Microsoft 365 needs to receive and send each domain's mail, and what tells others to refuse mail that only
  # claims to come from it.
  records = merge([
    for domain in local.domains : {
      "${domain}:mx"           = { domain = domain, name = domain, type = "MX", content = "${replace(domain, ".", "-")}.mail.protection.outlook.com", priority = 0 }
      "${domain}:spf"          = { domain = domain, name = domain, type = "TXT", content = "\"v=spf1 include:spf.protection.outlook.com -all\"", priority = null }
      "${domain}:dmarc"        = { domain = domain, name = "_dmarc.${domain}", type = "TXT", content = "\"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s\"", priority = null }
      "${domain}:autodiscover" = { domain = domain, name = "autodiscover.${domain}", type = "CNAME", content = "autodiscover.outlook.com", priority = null }
    }
  ]...)
}

data "cloudflare_zone" "mail" {
  for_each = local.domains

  filter = {
    name = each.key
  }
}

resource "cloudflare_dns_record" "mail" {
  for_each = local.records

  zone_id  = data.cloudflare_zone.mail[each.value.domain].id
  name     = each.value.name
  type     = each.value.type
  content  = each.value.content
  priority = each.value.priority
  ttl      = 3600
  proxied  = false
  comment  = "NCodeGroup/landing-zone/live/mail"
}
