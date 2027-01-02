terraform {
  required_version = "~> 1.13.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
  }

  # The audit account's bucket holds this root's state, under a key of its own (ADR-1009 decision 3). live/bootstrap
  # creates the bucket and its KMS key, so this root is applied once they exist. The pipeline's roles are in that
  # account themselves, so nothing here assumes another.
  backend "s3" {
    bucket       = "${local.state_bucket_prefix}-${var.audit_account_id}"
    key          = "mail/terraform.tfstate"
    region       = var.aws_region
    use_lockfile = true
  }

  # State and plans are encrypted with the audit account's KMS key (ADR-1009 decision 3).
  encryption {
    key_provider "aws_kms" "audit" {
      kms_key_id = "arn:aws:kms:${var.aws_region}:${var.audit_account_id}:${local.state_key_alias}"
      key_spec   = "AES_256"
      region     = var.aws_region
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
