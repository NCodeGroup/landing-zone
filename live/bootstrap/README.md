# bootstrap

The landing zone's first root: NCode Group's AWS organization, the `ncode-audit` account, and the S3 bucket and KMS
key in that account that hold the landing zone's OpenTofu state.

| Creates | Why |
| --- | --- |
| The organization, adopted with an `import` block | [ADR-1002](../../docs/decisions/1002-an-aws-organization-of-its-own.md) |
| The IAM account alias `ncode-mgmt` of the management account | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decisions 1 and 2 |
| The `ncode-audit` account and its IAM account alias | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decisions 1 and 3 |
| The state bucket `ncode-audit-tofu-state-<audit account ID>` and the KMS key `alias/ncode-audit-tofu-state` in `ncode-audit` | [ADR-1009](../../docs/decisions/1009-owner-applies-roots-with-short-lived-credentials.md) decisions 2 and 3 |

The owner applies it by hand, from their own machine, with short-lived credentials; no workflow holds credentials for
it ([ADR-1009](../../docs/decisions/1009-owner-applies-roots-with-short-lived-credentials.md)). Its first applies run
on local state encrypted with a passphrase, and then its state moves into the bucket it created and is encrypted with
the key it created: the numbered steps are in the runbook's
[AWS section](../../docs/runbook.md#1-aws-the-bootstrap-root).

Every value that names the operator, such as an account ID or a root email, comes from a `TF_VAR_` environment variable,
never from a committed file ([ADR-1001](../../docs/decisions/1001-the-landing-zone-is-public.md)).

<!-- BEGIN_TF_DOCS -->
<!-- prettier-ignore-start -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.13.0 |
| aws | ~> 6.69 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | ~> 6.69 |
| aws.audit | ~> 6.69 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_account_alias.audit](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_alias) | resource |
| [aws_iam_account_alias.management](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_alias) | resource |
| [aws_kms_alias.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_organizations_account.audit](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_account) | resource |
| [aws_organizations_organization.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_organization) | resource |
| [aws_s3_bucket.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_iam_policy_document.state_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.state_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_root\_email | Root email of the ncode-audit account: the recovery mailbox's sub-address named for the account (ADR-1003). | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key, and the provider's default Region. | `string` | n/a | yes |
| management\_account\_id | ID of the management account, ncode-mgmt. The AWS provider refuses to run against any other account. | `string` | n/a | yes |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. Null until the account exists. | `string` | `null` | no |
| organization\_id | ID of the organization created by hand before the first apply, which an import block adopts. Null once it is in the state. | `string` | `null` | no |
| state\_passphrase | Passphrase that encrypts the state and plans until they move into the audit account's bucket. Held in the owner's password manager. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| audit\_account\_id | ID of the ncode-audit account, which the backend and the encryption block read as audit\_account\_id once the state moves into its bucket. |
| organization\_id | ID of the organization. |
| state\_bucket | Name of the bucket that holds the landing zone's state. |
| state\_key\_arn | ARN of the KMS key that encrypts the landing zone's state and plans. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
