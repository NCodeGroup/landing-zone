output "organization_id" {
  description = "ID of the organization."
  value       = aws_organizations_organization.this.id
}

output "audit_account_id" {
  description = "ID of the ncode-audit account, which the backend and the encryption block read as audit_account_id once the state moves into its bucket."
  value       = aws_organizations_account.audit.id
}

output "state_bucket" {
  description = "Name of the bucket that holds the landing zone's state."
  value       = aws_s3_bucket.state.id
}

output "state_key_arn" {
  description = "ARN of the KMS key that encrypts the landing zone's state and plans."
  value       = aws_kms_key.state.arn
}
