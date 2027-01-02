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
