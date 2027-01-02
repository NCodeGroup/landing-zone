output "emergency_admin_object_id" {
  description = "Object ID of the emergency administrator, which names the account in the tenant's sign-in and audit logs."
  value       = azuread_user.emergency_admin.object_id
}

output "pipeline_client_ids" {
  description = "Client IDs each pipeline signs in to the tenant with, by pipeline and job, such as mail-plan. They are no secret."
  value       = { for name, app in azuread_application.pipeline : name => app.client_id }
}

output "domain_verification_records" {
  description = "The TXT record by which Microsoft verifies each mail domain, which live/mail publishes. It is public once published, and Microsoft empties it once the domain is verified."
  value       = { for domain, records in data.msgraph_resource.domain_verification : domain => records.output.txt }
}
