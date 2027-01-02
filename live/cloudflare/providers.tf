# Credentials come from the environment: CLOUDFLARE_API_TOKEN holds the token the owner makes for one session, and
# AWS_PROFILE names the owner's IAM Identity Center profile in the management account, which reaches ncode-audit
# (ADR-1009 decision 4).
provider "cloudflare" {}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.audit_account_id]

  assume_role {
    role_arn = "arn:aws:iam::${var.audit_account_id}:role/${local.audit_access_role}"
  }

  default_tags {
    tags = {
      source = "NCodeGroup/landing-zone/live/cloudflare"
    }
  }
}
