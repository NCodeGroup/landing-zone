# Credentials come from the environment: build/Start-EntraSession.ps1 sets ARM_TENANT_ID, ARM_CLIENT_ID and
# ARM_CLIENT_SECRET to the app it makes for one session (ADR-1018 decision 3), and AWS_PROFILE names the owner's IAM
# Identity Center profile in the management account, which reaches the state's bucket and key in ncode-audit.
provider "azuread" {
  use_cli = false
}

provider "msgraph" {
  use_cli = false
}
