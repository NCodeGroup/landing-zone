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
    condition = alltrue([
      for domain in ["ncode.io", "nidentity.io"] :
      porkbun_nameservers.this[domain].nameservers == tolist(["elisa.ns.cloudflare.com", "plato.ns.cloudflare.com"])
    ])
    error_message = "ncode.io and nidentity.io must be delegated to the Cloudflare pair of NCode Group's account."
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
    condition     = sort(keys(porkbun_dnssec_record.this)) == tolist(["ncode.io:2371", "nidentity.io:2371"])
    error_message = "The root must manage one DS record each for ncode.io and nidentity.io, and none for another domain."
  }

  assert {
    condition = porkbun_dnssec_record.this["nidentity.io:2371"].domain == "nidentity.io" && porkbun_dnssec_record.this["nidentity.io:2371"].ds_data == {
      key_tag     = "2371"
      algorithm   = 13
      digest_type = 2
      digest      = "3911A55ADADBE62E045270D6BABB88E1AD1DFE563EA28880461C84E6AA828249"
    }
    error_message = "nidentity.io's DS record must be key tag 2371, algorithm 13, digest type 2, with its SHA-256 digest."
  }

  assert {
    condition = porkbun_dnssec_record.this["ncode.io:2371"].domain == "ncode.io" && porkbun_dnssec_record.this["ncode.io:2371"].ds_data == {
      key_tag     = "2371"
      algorithm   = 13
      digest_type = 2
      digest      = "E82C2905DDA78FD1764500F399C209F8501CF71732A443701B89D1D9712AB4A3"
    }
    error_message = "ncode.io's DS record must be key tag 2371, algorithm 13, digest type 2, with its SHA-256 digest."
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
