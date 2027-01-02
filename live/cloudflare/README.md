# cloudflare

The landing zone's root for NCode Group's mail zones at Cloudflare and the tokens its mail pipeline manages them with.

| Manages | Why |
| --- | --- |
| The zones `ncodegroup.com` and `ncodegroup.net`, kept with `prevent_destroy`, and their DNSSEC | [ADR-1004](../../docs/decisions/1004-vendor-accounts-are-ncode-groups-own.md) decision 2 |
| A Cloudflare token for each job of the mail pipeline, which reads or changes those two zones' records alone, and its copy in the audit account's Parameter Store | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 6 |

The zones' records aren't here: the pipeline applies them from `live/mail`. The platform's zones are in
`identity-platform`.

This is a bootstrap root: it is applied from a shell on the bastion, whose change token the owner gives two more
permissions for that apply ([ADR-1020](../../docs/decisions/1020-the-bastions-change-token-gets-two-more-permissions-for-one-apply.md)).
The numbered steps are in the runbook's
[section 12](../../docs/runbook.md#12-cloudflare-the-mail-zones-and-the-pipelines-tokens).

<!-- BEGIN_TF_DOCS -->
<!-- prettier-ignore-start -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.13.0 |
| aws | ~> 6.69 |
| cloudflare | ~> 5.30 |
| time | ~> 0.14 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | ~> 6.69 |
| cloudflare | ~> 5.30 |
| time | ~> 0.14 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_ssm_parameter.cloudflare_token](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [cloudflare_account_token.pipeline](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/account_token) | resource |
| [cloudflare_zone.mail](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zone) | resource |
| [cloudflare_zone_dnssec.mail](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zone_dnssec) | resource |
| [time_rotating.pipeline_tokens](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/rotating) | resource |
| [cloudflare_account_api_token_permission_groups_list.zone](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/data-sources/account_api_token_permission_groups_list) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use, and keeps the pipeline's tokens. | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key in ncode-audit. | `string` | n/a | yes |
| cloudflare\_account\_id | ID of NCode Group's Cloudflare account, which holds the zones and the pipeline's tokens. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| ds\_records | The DS record of each zone, which live/registrar publishes once the domain is delegated to the zone. |
| nameservers | The nameservers Cloudflare assigns each zone, which live/registrar delegates its domain to. |
| pipeline\_tokens\_expire\_on | When the pipeline's tokens expire. An apply in the 30 days before it makes new ones. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
