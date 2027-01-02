locals {
  # The names live/bootstrap gives the state's bucket and KMS key alias, and the role OpenTofu reaches ncode-audit
  # through (ADR-1012); build/tests/entra-root.tests.ps1 checks that they match.
  audit_access_role   = "OrganizationAccountAccessRole"
  state_bucket_prefix = "ncode-audit-tofu-state"
  state_key_alias     = "alias/ncode-audit-tofu-state"

  # Microsoft's fixed IDs, the same in every tenant.
  global_administrator_role_id = "62e90394-69f5-4237-9190-012177145e10"
  restricted_guest_role_id     = "2af84b1e-32c8-42b7-82bc-daa82404023b"
}

# The last way in when the owner's own sign-in fails (ADR-1018 decision 4). It has no license and no mailbox.
resource "azuread_user" "emergency_admin" {
  user_principal_name         = var.emergency_admin_upn
  display_name                = "NCode Group Emergency Admin"
  password                    = var.emergency_admin_initial_password
  force_password_change       = true
  disable_password_expiration = true
  show_in_address_list        = false

  lifecycle {
    prevent_destroy = true
    # The state keeps only the first password, which the owner replaces by hand before anyone signs in.
    ignore_changes = [password, force_password_change]
  }
}

resource "azuread_directory_role_assignment" "emergency_admin" {
  role_id             = local.global_administrator_role_id
  principal_object_id = azuread_user.emergency_admin.object_id

  lifecycle {
    prevent_destroy = true
  }
}

# Only administrators approve apps, register apps and create tenants or security groups. They and whoever they give the
# Guest Inviter role invite guests.
resource "msgraph_update_resource" "authorization_policy" {
  url = "policies/authorizationPolicy"

  body = {
    allowInvitesFrom                          = "adminsAndGuestInviters"
    allowedToSignUpEmailBasedSubscriptions    = false
    allowEmailVerifiedUsersToJoinOrganization = false
    guestUserRoleId                           = local.restricted_guest_role_id
    defaultUserRolePermissions = {
      allowedToCreateApps             = false
      allowedToCreateSecurityGroups   = false
      allowedToCreateTenants          = false
      permissionGrantPoliciesAssigned = []
    }
  }
}

# Written out although it is the default, because a tenant whose policy is unwritten can refuse a passkey (error 135016).
resource "msgraph_update_resource" "passkeys" {
  url = "policies/authenticationMethodsPolicy/authenticationMethodConfigurations/fido2"

  body = {
    "@odata.type"                    = "#microsoft.graph.fido2AuthenticationMethodConfiguration"
    state                            = "enabled"
    isSelfServiceRegistrationAllowed = true
  }
}

# The domains of NCode Group's mail. Whoever can change a domain can sign in as its users, so they are here and not in the
# mail pipeline's root (ADR-1019 decision 2). Microsoft uses a domain only once its ownership is verified.
locals {
  mail_domains = toset(["ncodegroup.com", "ncodegroup.net"])
}

resource "msgraph_resource" "domain" {
  for_each = local.mail_domains

  url = "domains"
  body = {
    id = each.key
  }

  lifecycle {
    prevent_destroy = true
  }
}

data "msgraph_resource" "domain_verification" {
  for_each = local.mail_domains

  url = "domains/${msgraph_resource.domain[each.key].id}/verificationDnsRecords"
  response_export_values = {
    txt = "value[?recordType=='Txt'].text | [0]"
  }
}

# Runs once for each domain, and fails until live/mail publishes the domain's record and no other tenant holds the domain.
resource "msgraph_resource_action" "domain_verification" {
  for_each = local.mail_domains

  resource_url = "domains/${msgraph_resource.domain[each.key].id}"
  action       = "verify"
  method       = "POST"
}

resource "msgraph_update_resource" "domain_services" {
  for_each = local.mail_domains

  url = "domains/${msgraph_resource.domain[each.key].id}"
  body = {
    supportedServices = ["Email"]
  }

  # Microsoft updates only a verified domain.
  depends_on = [msgraph_resource_action.domain_verification]
}

# What each pipeline's GitHub environment signs in to the tenant as, with no stored credential. None gets a permission
# over domains, mailboxes, users or apps: those can grant access (ADR-1019).
locals {
  # live/bootstrap names the same subject.
  github_subject = "repo:NCodeGroup@12114478/landing-zone@1519762915"

  pipeline_apps = {
    mail-plan  = { display_name = "NCode Group Mail Pipeline - Plan", environment = "mail-plan", permission = "OrganizationalBranding.Read.All" }
    mail-apply = { display_name = "NCode Group Mail Pipeline - Apply", environment = "mail", permission = "OrganizationalBranding.ReadWrite.All" }
  }
}

data "azuread_service_principal" "graph" {
  client_id = "00000003-0000-0000-c000-000000000000"
}

resource "azuread_application" "pipeline" {
  for_each = local.pipeline_apps

  display_name            = each.value.display_name
  sign_in_audience        = "AzureADMyOrg"
  prevent_duplicate_names = true
}

resource "azuread_service_principal" "pipeline" {
  for_each = local.pipeline_apps

  client_id = azuread_application.pipeline[each.key].client_id
}

resource "azuread_application_federated_identity_credential" "pipeline" {
  for_each = local.pipeline_apps

  application_id = azuread_application.pipeline[each.key].id
  display_name   = "github-environment-${each.value.environment}"
  description    = "The GitHub environment ${each.value.environment} of NCodeGroup/landing-zone"
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = "${local.github_subject}:environment:${each.value.environment}"
  audiences      = ["api://AzureADTokenExchange"]
}

resource "azuread_app_role_assignment" "pipeline" {
  for_each = local.pipeline_apps

  app_role_id         = data.azuread_service_principal.graph.app_role_ids[each.value.permission]
  principal_object_id = azuread_service_principal.pipeline[each.key].object_id
  resource_object_id  = data.azuread_service_principal.graph.object_id
}
