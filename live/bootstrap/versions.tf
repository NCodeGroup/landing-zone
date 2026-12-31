terraform {
  required_version = "~> 1.13.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.69"
    }
  }

  # The audit account's bucket holds this root's state (ADR-1009 decision 3). The bucket is among the resources this
  # root creates, so the first applies run on local state from an untracked bootstrap_override.tf instead, as the
  # runbook's AWS section says.
  backend "s3" {
    bucket       = "${local.state_bucket_prefix}-${var.audit_account_id}"
    key          = "bootstrap/terraform.tfstate"
    region       = var.aws_region
    use_lockfile = true

    assume_role = {
      role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
    }
  }

  # State and plans are encrypted with the audit account's KMS key once the state is in its bucket, and with a key
  # derived from the owner's passphrase before then (ADR-1009 decisions 2 and 3). The override file of the first
  # applies makes the passphrase method primary; the fallback reads that local state when it moves into the bucket.
  encryption {
    key_provider "pbkdf2" "passphrase" {
      passphrase = var.state_passphrase
    }

    key_provider "aws_kms" "audit" {
      kms_key_id = "arn:aws:kms:${var.aws_region}:${var.audit_account_id}:${local.state_key_alias}"
      key_spec   = "AES_256"
      region     = var.aws_region

      assume_role = {
        role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
      }
    }

    method "aes_gcm" "passphrase" {
      keys = key_provider.pbkdf2.passphrase
    }

    method "aes_gcm" "audit" {
      keys = key_provider.aws_kms.audit
    }

    state {
      method   = method.aes_gcm.audit
      enforced = true

      fallback {
        method = method.aes_gcm.passphrase
      }
    }

    plan {
      method   = method.aes_gcm.audit
      enforced = true

      fallback {
        method = method.aes_gcm.passphrase
      }
    }
  }
}
