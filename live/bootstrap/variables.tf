variable "management_account_id" {
  description = "ID of the management account, ncode-mgmt. The AWS provider refuses to run against any other account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "management_account_id must be a 12-digit AWS account ID."
  }
}

variable "aws_region" {
  description = "Region of the state bucket and its KMS key, and the provider's default Region."
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be an AWS Region code, such as us-west-2."
  }
}

variable "audit_root_email" {
  description = "Root email of the ncode-audit account: the recovery mailbox's sub-address named for the account (ADR-1003)."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@+[:space:]]+\\+ncode-audit@[^@[:space:]]+$", var.audit_root_email))
    error_message = "audit_root_email must be the recovery mailbox's sub-address <mailbox>+ncode-audit@<domain>."
  }
}

variable "identity_root_email" {
  description = "Root email of the ncode-identity account: the recovery mailbox's sub-address named for the account (ADR-1003)."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@+[:space:]]+\\+ncode-identity@[^@[:space:]]+$", var.identity_root_email))
    error_message = "identity_root_email must be the recovery mailbox's sub-address <mailbox>+ncode-identity@<domain>."
  }
}

variable "organization_id" {
  description = "ID of the organization created by hand before the first apply, which an import block adopts. Null once it is in the state."
  type        = string
  default     = null

  validation {
    condition     = var.organization_id == null || can(regex("^o-[a-z0-9]{10,32}$", var.organization_id))
    error_message = "organization_id must be an AWS Organizations ID, such as o-exampleorgid, or null."
  }
}

variable "audit_account_id" {
  description = "ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use. Null until the account exists."
  type        = string
  default     = null

  validation {
    condition     = var.audit_account_id == null || can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "audit_account_id must be a 12-digit AWS account ID, or null."
  }
}

variable "state_passphrase" {
  description = "Passphrase that encrypts the state and plans until they move into the audit account's bucket. Held in the owner's password manager."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition     = var.state_passphrase == null ? true : length(var.state_passphrase) >= 32
    error_message = "state_passphrase must be at least 32 characters."
  }
}

variable "additional_regions" {
  description = "Regions other than aws_region that member accounts may use. The service control policies deny every other Region but to the global services."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for region in var.additional_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "additional_regions must hold only AWS Region codes, such as eu-central-1."
  }
}

variable "identity_center_import" {
  description = "IDs of the IAM Identity Center instance, identity store, administrators group and AdministratorAccess permission set made by hand before the first apply, which import blocks adopt. Null once they are in the state."
  type = object({
    instance_arn       = string
    identity_store_id  = string
    group_id           = string
    permission_set_arn = string
  })
  default = null

  validation {
    condition = var.identity_center_import == null ? true : alltrue([
      can(regex("^arn:aws:sso:::instance/ssoins-[a-zA-Z0-9.-]{16}$", var.identity_center_import.instance_arn)),
      can(regex("^d-[0-9a-f]{10}$", var.identity_center_import.identity_store_id)),
      can(regex("^([0-9a-f]{10}-)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.identity_center_import.group_id)),
      can(regex("^arn:aws:sso:::permissionSet/ssoins-[a-zA-Z0-9.-]{16}/ps-[a-zA-Z0-9.-]{16}$", var.identity_center_import.permission_set_arn)),
    ])
    error_message = "identity_center_import must hold an instance ARN, an identity store ID, a group ID and a permission set ARN, as aws sso-admin and aws identitystore print them, or be null."
  }
}

variable "budget_alert_email" {
  description = "Address the organization's budget alerts go to: the recovery mailbox's sub-address for them, off NCode Group's domains (ADR-1007)."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@+[:space:]]+\\+ncode-budget@[^@[:space:]]+$", var.budget_alert_email))
    error_message = "budget_alert_email must be the recovery mailbox's sub-address <mailbox>+ncode-budget@<domain>."
  }

  validation {
    condition     = !can(regex("@(ncode\\.io|nidentity\\.io|ncodegroup\\.com|ncodegroup\\.net)$", lower(var.budget_alert_email)))
    error_message = "budget_alert_email must be off NCode Group's domains (ADR-1007 decision 4)."
  }
}

variable "bastion_ca_certificate" {
  description = "PEM certificate of the certificate authority that issues the bastion's client certificate, which the bastion's IAM Roles Anywhere trust anchor trusts (ADR-1011). Read from the environment, never committed."
  type        = string

  validation {
    condition = alltrue([
      startswith(trimspace(var.bastion_ca_certificate), "-----BEGIN CERTIFICATE-----"),
      endswith(trimspace(var.bastion_ca_certificate), "-----END CERTIFICATE-----"),
      length(regexall("-----BEGIN CERTIFICATE-----", var.bastion_ca_certificate)) == 1,
    ])
    error_message = "bastion_ca_certificate must be one PEM certificate, from -----BEGIN CERTIFICATE----- to -----END CERTIFICATE-----."
  }
}

variable "bastion_certificate_cn" {
  description = "Common name in the subject of the bastion's client certificate, the one certificate the bastion's roles trust (ADR-1011). Read from the environment, never committed."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9._@-]{0,63}$", var.bastion_certificate_cn))
    error_message = "bastion_certificate_cn must be a common name of 1 to 64 letters, digits, dots, underscores, hyphens and at signs, without a wildcard."
  }
}
