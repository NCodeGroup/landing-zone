# Credentials come from the environment: AWS_PROFILE names the owner's IAM Identity Center profile in the management
# account, signed in with aws sso login (ADR-1009 decision 4).
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.management_account_id]

  default_tags {
    tags = local.tags
  }
}

# The audit account, through the role AWS Organizations creates in each account it creates. Its ID is known once the
# account exists, so the runbook's first apply targets the organization, its accounts and the management account's
# alias, and its second the rest.
provider "aws" {
  alias               = "audit"
  region              = var.aws_region
  allowed_account_ids = [aws_organizations_account.audit.id]

  assume_role {
    role_arn = "arn:aws:iam::${aws_organizations_account.audit.id}:role/${local.audit_access_role}"
  }

  default_tags {
    tags = local.tags
  }
}

# The platform's account, reached the same way, for its IAM account alias alone.
provider "aws" {
  alias               = "identity"
  region              = var.aws_region
  allowed_account_ids = [aws_organizations_account.identity.id]

  assume_role {
    role_arn = "arn:aws:iam::${aws_organizations_account.identity.id}:role/${local.audit_access_role}"
  }

  default_tags {
    tags = local.tags
  }
}
