output "role_assignments" {
  description = "Each assignment, with its role, principals and appScopeIds."
  value       = module.xdr_urbac_role_assignment.role_assignments
}

output "role_definition_ids" {
  description = "Map of custom role name to its role definition id."
  value       = module.xdr_urbac_role_assignment.role_definition_ids
}
