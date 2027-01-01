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

variable "import_existing" {
  description = "True only for an apply that adopts what Porkbun holds: the first apply, and the first after a domain joins local.domains in main.tf. Its import blocks then adopt each domain's nameservers and DS records."
  type        = bool
  default     = false
  nullable    = false
}
