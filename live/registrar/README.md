# registrar

The landing zone's root for NCode Group's domains at Porkbun, the registrar: each domain's nameservers and its DNSSEC
delegation signer (DS) records, through Porkbun's API.

| Manages | Why |
| --- | --- |
| The nameservers of each domain of the runbook's section 2 table, adopted with `import` blocks and kept with `prevent_destroy` | [ADR-1013](../../docs/decisions/1013-the-registrar-root-applies-with-a-porkbun-api-key.md) |
| The DS records of each domain whose zone is signed, adopted with `import` blocks | [ADR-1013](../../docs/decisions/1013-the-registrar-root-applies-with-a-porkbun-api-key.md) |

The domains are one list, `local.domains` in `main.tf`: a domain joins with one more entry, and its nameservers and DS
records change there when its zone moves. What the API can't set, or sets only with a key that may purchase, such as
auto-renew, the contacts, the registrar lock and WHOIS privacy, stays on Porkbun's website, as the runbook's
[Porkbun section](../../docs/runbook.md#6-porkbun-the-accounts-settings-and-its-second-owner) says.

The owner applies it by hand, from their own machine, with a Porkbun API key limited to these domains and to the
`domains` permission, and with short-lived AWS credentials for the state, which is in the audit account's bucket and
encrypted with its KMS key; no workflow holds a Porkbun key
([ADR-1009](../../docs/decisions/1009-owner-applies-roots-with-short-lived-credentials.md),
[ADR-1013](../../docs/decisions/1013-the-registrar-root-applies-with-a-porkbun-api-key.md)). The numbered steps are in
the runbook's [registrar section](../../docs/runbook.md#8-porkbun-the-registrar-root).

<!-- BEGIN_TF_DOCS -->
<!-- prettier-ignore-start -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.13.0 |
| porkbun | ~> 1.4 |

## Providers

| Name | Version |
| ---- | ------- |
| porkbun | ~> 1.4 |

## Resources

| Name | Type |
| ---- | ---- |
| [porkbun_dnssec_record.this](https://registry.terraform.io/providers/marcfrederick/porkbun/latest/docs/resources/dnssec_record) | resource |
| [porkbun_nameservers.this](https://registry.terraform.io/providers/marcfrederick/porkbun/latest/docs/resources/nameservers) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key in ncode-audit. | `string` | n/a | yes |
| import\_existing | True only for an apply that adopts what Porkbun holds: the first apply, and the first after a domain joins local.domains in main.tf. Its import blocks then adopt each domain's nameservers and DS records. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| domains | The domains whose nameservers this root manages. |
| ds\_records | The DS records this root manages, each named by its domain and key tag, such as ncode.io:2371. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
