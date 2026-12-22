# check blocks run after every plan and apply and warn, without blocking, about configuration that
# works but is probably not what was meant. The hard rules are the input validations, the
# postconditions on the lookups, and the preconditions on each assignment.

# An entry with no principals makes an assignment nobody holds.
check "entries_have_principals" {
  assert {
    condition     = alltrue([for a in values(var.role_assignments) : length(a.principal_ids) > 0])
    error_message = "These role_assignments entries set no principal_ids, so nobody holds them: ${join(", ", [for label, a in var.role_assignments : label if length(a.principal_ids) == 0])}."
  }
}

# A wildcard grows the role whenever Microsoft adds a permission under it, so what the role grants
# changes without a change here. The Unified RBAC version of granting `*` in Azure RBAC.
check "custom_roles_avoid_wildcards" {
  assert {
    condition     = alltrue(flatten([for d in values(var.role_definitions) : [for p in d.permissions : !strcontains(p, "*")]]))
    error_message = "These role_definitions use a wildcard, which takes in permissions Microsoft adds later; prefer the permissions themselves: ${join(", ", [for name, d in var.role_definitions : name if anytrue([for p in d.permissions : strcontains(p, "*")])])}."
  }
}

# Without the principal lookup the guard cannot see principal types, so a privileged role could go
# to a user.
check "guard_sees_principal_types" {
  assert {
    condition     = var.check_principals || !anytrue(values(local.guard_applied))
    error_message = "check_principals is false, so the privileged guard cannot check that these assignments go only to groups: ${join(", ", [for k, applied in local.guard_applied : k if applied])}."
  }
}

# Graph has no list of permissions to check against, so a string outside permissions.tf may be a
# typo or simply newer than the list.
check "custom_roles_use_known_permissions" {
  assert {
    condition     = alltrue([for ps in values(local.unknown_permissions) : length(ps) == 0])
    error_message = "These permissions are not among those Graph is known to accept, so check the spelling, and list the ones you have confirmed in additional_known_permissions: ${join("; ", [for name, ps in local.unknown_permissions : "${name}: ${join(", ", ps)}" if length(ps) > 0])}."
  }
}

# Graph takes these without complaint and leaves them out of the role.
check "custom_roles_keep_their_permissions" {
  assert {
    condition     = alltrue([for ps in values(local.lost_permissions) : length(ps) == 0])
    error_message = "Graph accepted these permissions in testing but did not keep them, so the role may not grant them and later plans may show a change. Read the role back in the portal: ${join("; ", [for name, ps in local.lost_permissions : "${name}: ${join(", ", ps)}" if length(ps) > 0])}."
  }
}
