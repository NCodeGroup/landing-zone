# Mocked providers only: no test reaches Microsoft or AWS (the OpenTofu rules in
# .github/instructions/opentofu.instructions.md).
mock_provider "azuread" {
  mock_resource "azuread_user" {
    defaults = {
      object_id = "00000000-0000-0000-0000-000000000001"
    }
  }

  mock_resource "azuread_application" {
    defaults = {
      id        = "/applications/00000000-0000-0000-0000-000000000002"
      client_id = "00000000-0000-0000-0000-000000000003"
    }
  }

  mock_resource "azuread_service_principal" {
    defaults = {
      object_id = "00000000-0000-0000-0000-000000000004"
    }
  }

  mock_data "azuread_service_principal" {
    defaults = {
      object_id = "00000000-0000-0000-0000-000000000005"
      app_role_ids = {
        "Domain.ReadWrite.All"                 = "00000000-0000-0000-0000-0000000000aa"
        "OrganizationalBranding.Read.All"      = "00000000-0000-0000-0000-0000000000bb"
        "OrganizationalBranding.ReadWrite.All" = "00000000-0000-0000-0000-0000000000cc"
      }
    }
  }
}

mock_provider "msgraph" {}

override_resource {
  target = msgraph_resource.domain["ncodegroup.com"]
  values = {
    id = "ncodegroup.com"
  }
}

override_resource {
  target = msgraph_resource.domain["ncodegroup.net"]
  values = {
    id = "ncodegroup.net"
  }
}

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

run "gives_each_pipeline_job_an_identity" {
  command = plan

  assert {
    condition = { for name, credential in azuread_application_federated_identity_credential.pipeline : name => credential.subject } == {
      mail-apply = "repo:NCodeGroup@12114478/landing-zone@1519762915:environment:mail"
      mail-plan  = "repo:NCodeGroup@12114478/landing-zone@1519762915:environment:mail-plan"
    }
    error_message = "Each pipeline app must trust its own GitHub environment of this repository and nothing else."
  }

  assert {
    condition = alltrue([
      for credential in azuread_application_federated_identity_credential.pipeline :
      credential.issuer == "https://token.actions.githubusercontent.com" && credential.audiences == tolist(["api://AzureADTokenExchange"])
    ])
    error_message = "Each pipeline app must accept GitHub Actions' tokens, made for Microsoft Entra ID, alone."
  }

  assert {
    condition = { for name, assignment in azuread_app_role_assignment.pipeline : name => assignment.app_role_id } == {
      mail-apply = "00000000-0000-0000-0000-0000000000cc"
      mail-plan  = "00000000-0000-0000-0000-0000000000bb"
    }
    error_message = "The pipeline apps must read and change the sign-in page's branding and nothing else (ADR-1019)."
  }

  assert {
    condition     = alltrue([for app in azuread_application.pipeline : app.sign_in_audience == "AzureADMyOrg" && startswith(app.display_name, "NCode Group ")])
    error_message = "Each pipeline app must belong to this tenant alone and carry NCode Group's name."
  }
}

run "adds_the_mail_domains" {
  command = plan

  assert {
    condition     = { for key, domain in msgraph_resource.domain : key => "${domain.url} ${domain.body.id}" } == { "ncodegroup.com" = "domains ncodegroup.com", "ncodegroup.net" = "domains ncodegroup.net" }
    error_message = "The tenant must get the two mail domains and no other."
  }

  assert {
    condition     = { for key, records in data.msgraph_resource.domain_verification : key => records.url } == { "ncodegroup.com" = "domains/ncodegroup.com/verificationDnsRecords", "ncodegroup.net" = "domains/ncodegroup.net/verificationDnsRecords" }
    error_message = "Each domain's own verification records must be read."
  }

  assert {
    # A mock can't fill the provider's free-form output, so the record's value shows only in a live plan.
    condition     = sort(keys(output.domain_verification_records)) == tolist(["ncodegroup.com", "ncodegroup.net"]) && alltrue([for records in data.msgraph_resource.domain_verification : records.response_export_values.txt == "value[?recordType=='Txt'].text | [0]"])
    error_message = "The root must print the TXT record that verifies each domain."
  }
}

run "verifies_the_mail_domains_for_email" {
  command = plan

  assert {
    condition     = { for key, call in msgraph_resource_action.domain_verification : key => "${call.method} ${call.resource_url}/${call.action}" } == { "ncodegroup.com" = "POST domains/ncodegroup.com/verify", "ncodegroup.net" = "POST domains/ncodegroup.net/verify" }
    error_message = "Each mail domain must be verified."
  }

  assert {
    condition     = { for key, domain in msgraph_update_resource.domain_services : key => "${domain.url} ${join(",", domain.body.supportedServices)}" } == { "ncodegroup.com" = "domains/ncodegroup.com Email", "ncodegroup.net" = "domains/ncodegroup.net Email" }
    error_message = "Each mail domain must serve email and nothing else."
  }
}
