# Mocked provider only: no test reaches Porkbun or AWS (the OpenTofu rules in .github/instructions/opentofu.instructions.md).
# No run sets var.import_existing: tofu test with a mocked provider panics on an import block it plans.
mock_provider "porkbun" {}

variables {
  audit_account_id = "222222222222"
  aws_region       = "us-west-2"
}

run "sets_each_domains_nameservers" {
  command = plan

  assert {
    condition = sort(keys(porkbun_nameservers.this)) == tolist([
      "ncode.io", "ncodegroup.com", "ncodegroup.net", "ncodeid.com", "ncodeid.net", "ncodeidentity.com",
      "ncodeidentity.net", "nidentity.io",
    ])
    error_message = "The root must manage the nameservers of the eight domains of the runbook's section 2 table."
  }

  assert {
    condition     = porkbun_nameservers.this["ncode.io"].nameservers == tolist(["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"])
    error_message = "ncode.io must be delegated to the Cloudflare pair of NCode Group's account."
  }

  assert {
    condition     = porkbun_nameservers.this["nidentity.io"].nameservers == tolist(["david.ns.cloudflare.com", "savanna.ns.cloudflare.com"])
    error_message = "nidentity.io must be delegated to the Cloudflare pair that serves its zone."
  }

  assert {
    condition = alltrue([
      for domain in ["ncodegroup.com", "ncodegroup.net"] :
      porkbun_nameservers.this[domain].nameservers == tolist(["ns1.he.net", "ns2.he.net", "ns3.he.net", "ns4.he.net", "ns5.he.net"])
    ])
    error_message = "ncodegroup.com and ncodegroup.net must be delegated to Hurricane Electric's five nameservers."
  }

  assert {
    condition = alltrue([
      for domain in ["ncodeid.com", "ncodeid.net", "ncodeidentity.com", "ncodeidentity.net"] :
      porkbun_nameservers.this[domain].nameservers == tolist([
        "curitiba.ns.porkbun.com", "fortaleza.ns.porkbun.com", "maceio.ns.porkbun.com", "salvador.ns.porkbun.com",
      ])
    ])
    error_message = "The platform's four domains must be delegated to Porkbun's four nameservers."
  }
}

run "sets_each_ds_record" {
  command = plan

  assert {
    condition     = length(porkbun_dnssec_record.this) == 0
    error_message = "The root must manage no DS record while the zones of ncode.io and nidentity.io move."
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
