output "guarded_assignments" {
  description = "The assignments the privileged guard checked."
  value       = module.xdr_urbac_role_assignment.guarded_assignments
}

output "role_assignments" {
  description = "Each assignment, with its role, principals and appScopeIds."
  value       = module.xdr_urbac_role_assignment.role_assignments
}

output "role_definitions" {
  description = "Each custom role, with its id, permissions and whether it is privileged."
  value       = module.xdr_urbac_role_assignment.role_definitions
}
