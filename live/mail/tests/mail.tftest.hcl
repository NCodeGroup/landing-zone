# Mocked provider only: no test reaches Cloudflare or AWS (the OpenTofu rules in
# .github/instructions/opentofu.instructions.md).
mock_provider "cloudflare" {}

override_data {
  target = data.cloudflare_zone.mail["ncodegroup.com"]
  values = {
    id = "zone-com"
  }
}

override_data {
  target = data.cloudflare_zone.mail["ncodegroup.net"]
  values = {
    id = "zone-net"
  }
}

variables {
  audit_account_id = "222222222222"
  aws_region       = "us-west-2"
}

run "sets_each_domains_mail_records" {
  command = plan

  assert {
    condition = { for key, record in cloudflare_dns_record.mail : key => "${record.zone_id} ${record.name} ${record.type} ${record.content}" } == {
      "ncodegroup.com:autodiscover" = "zone-com autodiscover.ncodegroup.com CNAME autodiscover.outlook.com"
      "ncodegroup.com:dmarc"        = "zone-com _dmarc.ncodegroup.com TXT \"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s\""
      "ncodegroup.com:mx"           = "zone-com ncodegroup.com MX ncodegroup-com.mail.protection.outlook.com"
      "ncodegroup.com:spf"          = "zone-com ncodegroup.com TXT \"v=spf1 include:spf.protection.outlook.com -all\""
      "ncodegroup.com:verification" = "zone-com ncodegroup.com TXT \"MS=ms10691503\""
      "ncodegroup.net:autodiscover" = "zone-net autodiscover.ncodegroup.net CNAME autodiscover.outlook.com"
      "ncodegroup.net:dmarc"        = "zone-net _dmarc.ncodegroup.net TXT \"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s\""
      "ncodegroup.net:mx"           = "zone-net ncodegroup.net MX ncodegroup-net.mail.protection.outlook.com"
      "ncodegroup.net:spf"          = "zone-net ncodegroup.net TXT \"v=spf1 include:spf.protection.outlook.com -all\""
      "ncodegroup.net:verification" = "zone-net ncodegroup.net TXT \"MS=ms29171733\""
    }
    error_message = "Each domain's own zone must hold its MX, SPF, DMARC, autodiscover and verification records, and no other."
  }

  assert {
    condition     = alltrue([for record in cloudflare_dns_record.mail : record.type == "MX" ? record.priority == 0 : record.priority == null])
    error_message = "Each MX record must have priority 0, and no other record one."
  }

  assert {
    condition     = alltrue([for record in cloudflare_dns_record.mail : record.proxied == false && record.ttl == 3600])
    error_message = "No mail record may go through Cloudflare's proxy, and each must have a TTL of one hour."
  }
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
