# mail

The landing zone's root for the DNS records of NCode Group's mail domains, `ncodegroup.com` and `ncodegroup.net`, and for
the branding of its Microsoft tenant's sign-in page.

| Manages | Why |
| --- | --- |
| Each domain's MX, SPF and autodiscover records, which Microsoft 365 needs | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 1 |
| The record by which Microsoft verifies that NCode Group's tenant owns each domain, which [`live/entra`](../entra/README.md) prints | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 1 |
| The two records of each domain's DKIM keys, by which receivers check that Microsoft 365 signed its mail | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 1 |
| Each domain's DMARC record, which has receivers refuse mail that only claims to come from it | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 1 |
| The sign-in page's background color, its two logos and its favicon | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 1, [ADR-1023](../../docs/decisions/1023-the-mail-pipeline-uploads-the-sign-in-pages-images-with-curl.md) |

A pipeline applies this root, never a shell: [`mail.yml`](../../.github/workflows/mail.yml) plans each change on `main`,
and applies that same plan once the owner has read it and approved the run
([ADR-1016](../../docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md)). The numbered
steps are in the runbook's [section 13](../../docs/runbook.md#13-the-mail-pipeline). The zones are in
[`live/cloudflare`](../cloudflare/README.md).

The images in `branding/` come unaltered from a release of [`NCodeGroup/brand`](https://github.com/NCodeGroup/brand).
They aren't under this repository's license: they are NCode Group's marks, which the brand's
[TRADEMARKS.md](https://github.com/NCodeGroup/brand/blob/main/TRADEMARKS.md) covers. Never edit one. To take a newer
release, which the script downloads and verifies, run from the repository root:

```powershell
node live/mail/branding/vendor-brand.mjs --lock live/mail/branding/brand.lock.json --update <version>
```

<!-- BEGIN_TF_DOCS -->
<!-- prettier-ignore-start -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.13.0 |
| cloudflare | ~> 5.30 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | ~> 5.30 |
| terraform | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_dns_record.mail](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/dns_record) | resource |
| [terraform_data.branding_color](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.branding_image](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [cloudflare_zone.mail](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/data-sources/zone) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key in ncode-audit. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| records | The DNS records the root manages, each as its name and type. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
