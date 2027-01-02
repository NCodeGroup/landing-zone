# entra

The landing zone's root for access to NCode Group's Microsoft 365 tenant, `ncodegroup.onmicrosoft.com`.

| Manages | Why |
| --- | --- |
| The emergency administrator and its role, kept with `prevent_destroy` | [ADR-1018](../../docs/decisions/1018-the-microsoft-tenants-access-is-a-bootstrap-root.md) decision 4 |
| What users and guests may do: only administrators approve or register apps and create tenants, and only they and holders of the Guest Inviter role invite guests | [ADR-1018](../../docs/decisions/1018-the-microsoft-tenants-access-is-a-bootstrap-root.md) decision 1 |
| The passkey policy | [ADR-1005](../../docs/decisions/1005-vendor-sign-in-and-second-owners.md) decision 1 |
| The mail domains `ncodegroup.com` and `ncodegroup.net`, kept with `prevent_destroy`, the record that verifies each, and their verification for email | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) decision 2 |
| The app each pipeline signs in as, one that plans and one that applies, each for one GitHub environment and with one permission | [ADR-1019](../../docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) |

The owner's own account, made at sign-up, and the tenant's security defaults are not in this root. Removing one of the
two policies from it leaves the tenant's setting as it is, since the provider only updates them.

This is a bootstrap root: it is applied from a shell, with an app that `build/Start-EntraSession.ps1` makes for one session
and `build/Stop-EntraSession.ps1` deletes. The numbered steps are in the runbook's
[Microsoft 365 section](../../docs/runbook.md#10-microsoft-365-the-tenant-and-its-access).

<!-- BEGIN_TF_DOCS -->
<!-- prettier-ignore-start -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.13.0 |
| azuread | ~> 3.10 |
| msgraph | ~> 0.6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| azuread | ~> 3.10 |
| msgraph | ~> 0.6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azuread_app_role_assignment.pipeline](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/app_role_assignment) | resource |
| [azuread_application.pipeline](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application) | resource |
| [azuread_application_federated_identity_credential.pipeline](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_federated_identity_credential) | resource |
| [azuread_directory_role_assignment.emergency_admin](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/directory_role_assignment) | resource |
| [azuread_service_principal.pipeline](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal) | resource |
| [azuread_user.emergency_admin](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/user) | resource |
| [msgraph_resource.domain](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/resources/resource) | resource |
| [msgraph_resource_action.domain_verification](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [msgraph_update_resource.authorization_policy](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [msgraph_update_resource.domain_services](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [msgraph_update_resource.passkeys](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [azuread_service_principal.graph](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/service_principal) | data source |
| [msgraph_resource.domain_verification](https://registry.terraform.io/providers/microsoft/msgraph/latest/docs/data-sources/resource) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| audit\_account\_id | ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. | `string` | n/a | yes |
| aws\_region | Region of the state bucket and its KMS key in ncode-audit. | `string` | n/a | yes |
| emergency\_admin\_upn | Sign-in name of the emergency administrator, at the tenant's own onmicrosoft.com domain, which no domain of NCode Group's can take down (ADR-1017). | `string` | n/a | yes |
| emergency\_admin\_initial\_password | Random password the emergency administrator is created with. Nobody uses it: it stays in the encrypted state, and the owner resets it before the first sign-in. Needed only by the apply that creates the account. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| domain\_verification\_records | The TXT record by which Microsoft verifies each mail domain, which live/mail publishes. It is public once published, and Microsoft empties it once the domain is verified. |
| emergency\_admin\_object\_id | Object ID of the emergency administrator, which names the account in the tenant's sign-in and audit logs. |
| pipeline\_client\_ids | Client IDs each pipeline signs in to the tenant with, by pipeline and job, such as mail-plan. They are no secret. |
<!-- prettier-ignore-end -->
<!-- END_TF_DOCS -->
