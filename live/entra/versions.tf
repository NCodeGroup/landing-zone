terraform {
  required_version = "~> 1.13.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
    # azuread has no resource for the tenant's authorization policy or its passkey policy.
    msgraph = {
      source  = "microsoft/msgraph"
      version = "~> 0.6.0"
    }
  }

  # The audit account's bucket holds this root's state, under a key of its own (ADR-1009 decision 3). live/bootstrap
  # creates the bucket and its KMS key, so this root is applied once they exist.
  backend "s3" {
    bucket       = "${local.state_bucket_prefix}-${var.audit_account_id}"
    key          = "entra/terraform.tfstate"
    region       = var.aws_region
    use_lockfile = true

    assume_role = {
      role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
    }
  }

  # State and plans are encrypted with the audit account's KMS key (ADR-1009 decision 3).
  encryption {
    key_provider "aws_kms" "audit" {
      kms_key_id = "arn:aws:kms:${var.aws_region}:${var.audit_account_id}:${local.state_key_alias}"
      key_spec   = "AES_256"
      region     = var.aws_region

      assume_role = {
        role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
      }
    }

    method "aes_gcm" "audit" {
      keys = key_provider.aws_kms.audit
    }

    state {
      method   = method.aes_gcm.audit
      enforced = true
    }

    plan {
      method   = method.aes_gcm.audit
      enforced = true
    }
  }
}
