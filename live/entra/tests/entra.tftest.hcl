# Mocked providers only: no test reaches Microsoft or AWS (the OpenTofu rules in
# .github/instructions/opentofu.instructions.md).
mock_provider "azuread" {
  mock_resource "azuread_user" {
    defaults = {
      object_id = "00000000-0000-0000-0000-000000000001"
    }
  }
}

mock_provider "msgraph" {}

variables {
  audit_account_id                 = "222222222222"
  aws_region                       = "us-west-2"
  emergency_admin_upn              = "example@ncodegroup.onmicrosoft.com"
  emergency_admin_initial_password = "0123456789abcdef0123456789abcdef"
}

run "creates_the_emergency_administrator" {
  command = plan

  assert {
    condition     = azuread_user.emergency_admin.user_principal_name == "example@ncodegroup.onmicrosoft.com" && azuread_user.emergency_admin.display_name == "NCode Group Emergency Admin"
    error_message = "The emergency administrator must have the given sign-in name and NCode Group's name."
  }

  assert {
    condition     = azuread_user.emergency_admin.force_password_change && azuread_user.emergency_admin.disable_password_expiration
    error_message = "The emergency administrator's first password must be changed at sign-in, and its own must not expire."
  }

  assert {
    condition     = azuread_directory_role_assignment.emergency_admin.role_id == "62e90394-69f5-4237-9190-012177145e10"
    error_message = "The emergency administrator must be a Global Administrator."
  }
}

run "leaves_access_to_administrators" {
  command = plan

  assert {
    condition     = msgraph_update_resource.authorization_policy.url == "policies/authorizationPolicy"
    error_message = "The tenant's authorization policy must be the one updated."
  }

  assert {
    condition     = msgraph_update_resource.authorization_policy.body.allowInvitesFrom == "adminsAndGuestInviters"
    error_message = "Only administrators and guest inviters may invite guests."
  }

  assert {
    condition     = !msgraph_update_resource.authorization_policy.body.allowedToSignUpEmailBasedSubscriptions && !msgraph_update_resource.authorization_policy.body.allowEmailVerifiedUsersToJoinOrganization
    error_message = "Nobody may join the tenant or sign up for a subscription in it with an email address alone."
  }

  assert {
    condition     = msgraph_update_resource.authorization_policy.body.guestUserRoleId == "2af84b1e-32c8-42b7-82bc-daa82404023b"
    error_message = "A guest must have Microsoft's restricted guest role."
  }

  assert {
    condition = alltrue([
      for permission in ["allowedToCreateApps", "allowedToCreateSecurityGroups", "allowedToCreateTenants"] :
      !msgraph_update_resource.authorization_policy.body.defaultUserRolePermissions[permission]
    ])
    error_message = "A user who is no administrator may create no app, security group or tenant."
  }

  assert {
    condition     = length(msgraph_update_resource.authorization_policy.body.defaultUserRolePermissions.permissionGrantPoliciesAssigned) == 0
    error_message = "A user who is no administrator may approve no app."
  }
}

run "turns_passkeys_on" {
  command = plan

  assert {
    condition     = msgraph_update_resource.passkeys.body.state == "enabled" && msgraph_update_resource.passkeys.body.isSelfServiceRegistrationAllowed
    error_message = "Passkeys must be enabled, and each user must be able to register one (ADR-1005 decision 1)."
  }
}

run "needs_no_password_once_the_account_exists" {
  command = plan

  variables {
    emergency_admin_initial_password = null
  }

  assert {
    condition     = azuread_user.emergency_admin.user_principal_name == "example@ncodegroup.onmicrosoft.com"
    error_message = "The root must plan without the initial password."
  }
}

run "rejects_an_emergency_administrator_at_a_domain_of_ncode_groups" {
  command = plan

  variables {
    emergency_admin_upn = "example@ncodegroup.com"
  }

  expect_failures = [var.emergency_admin_upn]
}

run "rejects_a_short_initial_password" {
  command = plan

  variables {
    emergency_admin_initial_password = "0123456789abcdef0123456789abcde"
  }

  expect_failures = [var.emergency_admin_initial_password]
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
