variable "aws_region" {
  description = "Region of the state bucket and its KMS key in ncode-audit."
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be an AWS Region code, such as us-west-2."
  }
}

variable "audit_account_id" {
  description = "ID of the ncode-audit account, which names the state bucket and the KMS key the backend and the encryption use, and keeps the pipeline's tokens."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "audit_account_id must be a 12-digit AWS account ID."
  }
}

variable "cloudflare_account_id" {
  description = "ID of NCode Group's Cloudflare account, which holds the zones and the pipeline's tokens."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be a Cloudflare account ID of 32 hexadecimal digits."
  }
}
