# bootstrap

The landing zone's first root: NCode Group's AWS organization, its service control policies, trail and budget, the
`ncode-audit` and `ncode-identity` accounts, the S3 bucket and KMS key in `ncode-audit` that hold the landing zone's
OpenTofu state, the administrators' sign-in through IAM Identity Center, and the bastion's IAM Roles Anywhere identity
and its roles in every account.

| Creates | Why |
| --- | --- |
| The organization, adopted with an `import` block | [ADR-1002](../../docs/decisions/1002-an-aws-organization-of-its-own.md) |
| The IAM account alias `ncode-mgmt` of the management account | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decisions 1 and 2 |
| The `ncode-audit` account and its IAM account alias | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decisions 1 and 3 |
| The `ncode-identity` account, the hosted platform's, and its IAM account alias | [ADR-1015](../../docs/decisions/1015-the-platform-gets-a-new-aws-account.md) decision 1 |
| The state bucket `ncode-audit-tofu-state-<audit account ID>` and the KMS key `alias/ncode-audit-tofu-state` in `ncode-audit` | [ADR-1009](../../docs/decisions/1009-owner-applies-roots-with-short-lived-credentials.md) decisions 2 and 3 |
| The organization trail `ncode-organization`, of every account's management events in every Region, and its bucket and KMS key in `ncode-audit` | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decision 3 |
| The service control policies `ncode-bastion`, `ncode-guardrails`, `ncode-trail` and `ncode-regions`, attached to the organization's root | [ADR-1006](../../docs/decisions/1006-aws-accounts-and-service-control-policies.md) decision 5 |
| The group `administrators`, the permission set `AdministratorAccess` and its assignment to `ncode-mgmt` in IAM Identity Center, adopted with `import` blocks | [ADR-1005](../../docs/decisions/1005-vendor-sign-in-and-second-owners.md) decisions 1 to 3 |
| The assignment of the group `administrators`, with `AdministratorAccess`, to each member account in IAM Identity Center, so the access portal lists every account | [ADR-1012](../../docs/decisions/1012-administrators-sign-in-to-every-account.md) |
| The bastion's IAM Roles Anywhere trust anchor and profile and its roles `ncode-bastion-read`, `ncode-bastion-change` and `ncode-bastion-crl-publisher` in `ncode-mgmt`, and the stack sets that give every member account the read-only role and each but `ncode-audit` the change role and its boundary | [ADR-1011](../../docs/decisions/1011-the-bastion-reads-without-a-sign-in.md) |
| The organization's monthly budget in `ncode-mgmt`, which alerts on actual and forecast spend | [ADR-1007](../../docs/decisions/1007-budget-alerts-at-every-billing-vendor.md) decisions 1, 3 and 4 |
| GitHub Actions' identity provider and the roles of each pipeline in `ncode-audit`: one plans and one applies its root, each for one GitHub environment | [ADR-1016](../../docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md) decisions 4 to 6, [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) |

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
| aws.identity | ~> 6.69 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_budgets_budget.organization](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/budgets_budget) | resource |
| [aws_cloudformation_stack_set.bastion_change](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudformation_stack_set) | resource |
| [aws_cloudformation_stack_set.bastion_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudformation_stack_set) | resource |
| [aws_cloudformation_stack_set_instance.bastion_change](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudformation_stack_set_instance) | resource |
| [aws_cloudformation_stack_set_instance.bastion_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudformation_stack_set_instance) | resource |
| [aws_cloudtrail.organization](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudtrail) | resource |
| [aws_iam_account_alias.audit](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_alias) | resource |
| [aws_iam_account_alias.identity](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_alias) | resource |
| [aws_iam_account_alias.management](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_alias) | resource |
| [aws_iam_openid_connect_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_openid_connect_provider) | resource |
| [aws_iam_role.bastion_change](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.bastion_crl_publisher](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.bastion_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.pipeline](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.bastion_change](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.bastion_crl_publisher](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.bastion_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.pipeline](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.bastion_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_identitystore_group.administrators](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group) | resource |
| [aws_kms_alias.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_alias.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_kms_key.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_organizations_account.audit](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_account) | resource |
| [aws_organizations_account.identity](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_account) | resource |
| [aws_organizations_organization.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_organization) | resource |
| [aws_organizations_policy.member_accounts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy) | resource |
| [aws_organizations_policy_attachment.member_accounts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy_attachment) | resource |
| [aws_rolesanywhere_profile.bastion](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/rolesanywhere_profile) | resource |
| [aws_rolesanywhere_trust_anchor.bastion](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/rolesanywhere_trust_anchor) | resource |
| [aws_s3_bucket.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_ownership_controls.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_versioning.trail](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_ssoadmin_account_assignment.administrators_management](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_account_assignment) | resource |
| [aws_ssoadmin_account_assignment.administrators_member](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_account_assignment) | resource |
| [aws_ssoadmin_managed_policy_attachment.administrators](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_managed_policy_attachment) | resource |
| [aws_ssoadmin_permission_set.administrators](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_iam_policy_document.state_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.state_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_ssoadmin_instances.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssoadmin_instances) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_root\_email | Root email of the ncode-audit account: the recovery mailbox's sub-address named for the account (ADR-1003). | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key, and the provider's default Region. | `string` | n/a | yes |
| bastion\_ca\_certificate | PEM certificate of the certificate authority that issues the bastion's client certificate, which the bastion's IAM Roles Anywhere trust anchor trusts (ADR-1011). Read from the environment, never committed. | `string` | n/a | yes |
| bastion\_certificate\_cn | Common name in the subject of the bastion's client certificate, the one certificate the bastion's roles trust (ADR-1011). Read from the environment, never committed. | `string` | n/a | yes |
| budget\_alert\_email | Address the organization's budget alerts go to: the recovery mailbox's sub-address for them, off NCode Group's domains (ADR-1007). | `string` | n/a | yes |
| identity\_root\_email | Root email of the ncode-identity account: the recovery mailbox's sub-address named for the account (ADR-1003). | `string` | n/a | yes |
| management\_account\_id | ID of the management account, ncode-mgmt. The AWS provider refuses to run against any other account. | `string` | n/a | yes |
| additional\_regions | Regions other than aws\_region that member accounts may use. The service control policies deny every other Region but to the global services. | `list(string)` | `[]` | no |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. Null until the account exists. | `string` | `null` | no |
| identity\_center\_import | IDs of the IAM Identity Center instance, identity store, administrators group and AdministratorAccess permission set made by hand before the first apply, which import blocks adopt. Null once they are in the state. | ```object({ instance_arn = string identity_store_id = string group_id = string permission_set_arn = string })``` | `null` | no |
| organization\_id | ID of the organization created by hand before the first apply, which an import block adopts. Null once it is in the state. | `string` | `null` | no |
| state\_passphrase | Passphrase that encrypts the state and plans until they move into the audit account's bucket. Held in the owner's password manager. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| audit\_account\_id | ID of the ncode-audit account, which the backend and the encryption block read as audit\_account\_id once the state moves into its bucket. |
| bastion\_change\_role\_arn | ARN of the bastion's change role in ncode-mgmt. |
| bastion\_crl\_publisher\_role\_arn | ARN of the role that imports and updates the revocation list of the bastion's certificate authority. |
| bastion\_profile\_arn | ARN of the bastion's IAM Roles Anywhere profile, which the bastion's signing helper names. |
| bastion\_read\_role\_arn | ARN of the bastion's read-only role in ncode-mgmt. |
| bastion\_trust\_anchor\_arn | ARN of the bastion's IAM Roles Anywhere trust anchor, which the bastion's signing helper names. |
| identity\_account\_id | ID of the ncode-identity account, which identity-platform's roots name as their AWS account. |
| organization\_id | ID of the organization. |
| pipeline\_role\_arns | ARNs of the roles each pipeline plans and applies its root with, by pipeline and job, such as mail-plan. |
| state\_bucket | Name of the bucket that holds the landing zone's state. |
| state\_key\_arn | ARN of the KMS key that encrypts the landing zone's state and plans. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
