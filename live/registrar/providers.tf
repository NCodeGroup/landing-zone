# Credentials come from the environment: PORKBUN_API_KEY and PORKBUN_SECRET_API_KEY hold the Porkbun API key that
# ADR-1013 gives the owner, and AWS_PROFILE names the owner's IAM Identity Center profile in the management account,
# signed in with aws sso login, which reaches the state's bucket and key in ncode-audit (ADR-1009 decision 4).
provider "porkbun" {}
