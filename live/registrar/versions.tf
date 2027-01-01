terraform {
  required_version = "~> 1.13.0"

  required_providers {
    porkbun = {
      source = "marcfrederick/porkbun"
      # Before 1.4.0, destroying porkbun_nameservers empties the domain's nameservers, which takes the domain offline.
      # Cooldown exception, ADR-0009 decision 3 in docs/decisions/project-template/: 1.4.0, published
      # 2026-12-29T23:07Z, is adopted before it is three days old, as the owner authorized on 2027-01-01 in #34. Remove
      # this exception comment once 1.4.0 is three days old, after 2027-01-01T23:07Z.
      version = "~> 1.4"
    }
  }

  # The audit account's bucket holds this root's state, under a key of its own (ADR-1009 decision 3). live/bootstrap
  # creates the bucket and its KMS key, so this root is applied once they exist.
  backend "s3" {
    bucket       = "${local.state_bucket_prefix}-${var.audit_account_id}"
    key          = "registrar/terraform.tfstate"
    region       = var.aws_region
    use_lockfile = true

    assume_role = {
      role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
    }
  }

  # State and plans are encrypted with the audit account's KMS key, as live/bootstrap's are once its state is in the
  # bucket (ADR-1009 decision 3).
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
