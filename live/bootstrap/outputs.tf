output "organization_id" {
  description = "ID of the organization."
  value       = aws_organizations_organization.this.id
}

output "audit_account_id" {
  description = "ID of the ncode-audit account, which the backend and the encryption block read as audit_account_id once the state moves into its bucket."
  value       = aws_organizations_account.audit.id
}

output "identity_account_id" {
  description = "ID of the ncode-identity account, which identity-platform's roots name as their AWS account."
  value       = aws_organizations_account.identity.id
}

output "state_bucket" {
  description = "Name of the bucket that holds the landing zone's state."
  value       = aws_s3_bucket.state.id
}

output "state_key_arn" {
  description = "ARN of the KMS key that encrypts the landing zone's state and plans."
  value       = aws_kms_key.state.arn
}

output "bastion_trust_anchor_arn" {
  description = "ARN of the bastion's IAM Roles Anywhere trust anchor, which the bastion's signing helper names."
  value       = aws_rolesanywhere_trust_anchor.bastion.arn
}

output "bastion_profile_arn" {
  description = "ARN of the bastion's IAM Roles Anywhere profile, which the bastion's signing helper names."
  value       = aws_rolesanywhere_profile.bastion.arn
}

output "bastion_read_role_arn" {
  description = "ARN of the bastion's read-only role in ncode-mgmt."
  value       = aws_iam_role.bastion_read.arn
}

output "bastion_change_role_arn" {
  description = "ARN of the bastion's change role in ncode-mgmt."
  value       = aws_iam_role.bastion_change.arn
}

output "bastion_crl_publisher_role_arn" {
  description = "ARN of the role that imports and updates the revocation list of the bastion's certificate authority."
  value       = aws_iam_role.bastion_crl_publisher.arn
}

output "pipeline_role_arns" {
  description = "ARNs of the roles each pipeline plans and applies its root with, by pipeline and job, such as mail-plan."
  value       = { for name, role in aws_iam_role.pipeline : name => role.arn }
}
