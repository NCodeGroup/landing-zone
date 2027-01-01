output "emergency_admin_object_id" {
  description = "Object ID of the emergency administrator, which names the account in the tenant's sign-in and audit logs."
  value       = azuread_user.emergency_admin.object_id
}
