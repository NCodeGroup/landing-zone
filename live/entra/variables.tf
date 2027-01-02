variable "aws_region" {
  description = "Region of the state bucket and its KMS key in ncode-audit."
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be an AWS Region code, such as us-west-2."
  }
}

variable "audit_account_id" {
  description = "ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "audit_account_id must be a 12-digit AWS account ID."
  }
}

variable "emergency_admin_upn" {
  description = "Sign-in name of the emergency administrator, at the tenant's own onmicrosoft.com domain, which no domain of NCode Group's can take down (ADR-1017)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]*@ncodegroup\\.onmicrosoft\\.com$", var.emergency_admin_upn))
    error_message = "emergency_admin_upn must be a lowercase name at ncodegroup.onmicrosoft.com (ADR-1017 decision 3)."
  }
}

variable "emergency_admin_initial_password" {
  description = "Random password the emergency administrator is created with. Nobody uses it: it stays in the encrypted state, and the owner resets it before the first sign-in. Needed only by the apply that creates the account."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition     = var.emergency_admin_initial_password == null ? true : length(var.emergency_admin_initial_password) >= 32
    error_message = "emergency_admin_initial_password must have at least 32 characters."
  }
}
