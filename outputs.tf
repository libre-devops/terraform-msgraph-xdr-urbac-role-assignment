output "guarded_assignments" {
  description = "The keys of assignments the privileged guard applied to."
  value       = [for k, applied in local.guard_applied : k if applied]
}

output "principal_ids" {
  description = "The distinct principal ids that received an assignment."
  value       = local.principal_ids
}

output "role_assignment_ids" {
  description = "Map of assignment key (\"label|rN\") to the id Graph gave the assignment."
  value       = { for k, r in msgraph_resource.role_assignment : k => r.id }
}

output "role_assignment_ids_zipmap" {
  description = "Map of assignment key to an object of its display name and id, for easy composition."
  value       = { for k, r in msgraph_resource.role_assignment : k => { name = local.display_names[k], id = r.id } }
}

output "role_assignments" {
  description = "Map of assignment key to its id, display name, role, principals and appScopeIds."
  value = {
    for k, r in msgraph_resource.role_assignment : k => {
      id                 = r.id
      display_name       = local.display_names[k]
      role_definition_id = local.role_definition_ids[k]
      principal_ids      = sort(local.assignments[k].principal_ids)
      app_scope_ids      = local.app_scope_ids[k]
    }
  }
}

output "role_definition_ids" {
  description = "Map of custom role name to its role definition id (feed this to role_ids in other calls)."
  value       = { for k, r in msgraph_resource.role_definition : k => r.id }
}

output "role_definition_ids_zipmap" {
  description = "Map of custom role name to an object of its name and id, for easy composition."
  value       = { for k, r in msgraph_resource.role_definition : k => { name = k, id = r.id } }
}

output "role_definitions" {
  description = "Map of custom role name to its id, description, permissions and whether it is privileged."
  value = {
    for k, r in msgraph_resource.role_definition : k => {
      id          = r.id
      description = var.role_definitions[k].description
      permissions = sort(var.role_definitions[k].permissions)
      privileged = anytrue(flatten([
        for a in var.role_definitions[k].permissions : [
          for i, p in var.privileged_permissions :
          length(regexall(local.privileged_regexes[i], a)) > 0 || length(regexall("^${replace(replace(a, ".", "\\."), "*", ".*")}$", p)) > 0
        ]
      ]))
    }
  }
}

output "scopes" {
  description = "The distinct appScopeIds the assignments cover."
  value       = distinct(flatten(values(local.app_scope_ids)))
}
