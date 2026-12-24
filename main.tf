# Custom roles first, then the lookups the assignments need, then the assignments. Everything goes
# through Graph's unified role management API, provider "defender".

resource "msgraph_resource" "role_definition" {
  for_each = var.role_definitions

  url         = local.roles_url
  api_version = var.api_version
  # An empty description clears the old one. The provider does not send a null.
  body = {
    displayName     = each.key
    description     = each.value.description == null ? "" : each.value.description
    rolePermissions = [{ allowedResourceActions = local.sent_permissions[each.key] }]
  }

  update_method           = "PATCH"
  ignore_missing_property = true

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

# A role given by display name is looked up, so a typo fails the plan naming the role, not the
# apply. A role this call creates is not there yet: use role_definition_keys for those.
data "msgraph_resource" "role_by_name" {
  for_each = local.role_names

  url         = local.roles_url
  api_version = var.api_version

  query_parameters = {
    "$filter" = ["displayName eq '${replace(each.key, "'", "''")}'"]
  }

  response_export_values = {
    found       = "length(value)"
    id          = "value[0].id"
    permissions = "value[0].rolePermissions[].allowedResourceActions[]"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition     = try(self.output.found, 0) == 1
      error_message = try(self.output.found, 0) == 0 ? "No Unified RBAC role is named \"${each.key}\". Use the role's display name exactly as the portal shows it, or role_definition_keys for a role this call creates." : "More than one Unified RBAC role is named \"${each.key}\". Give the role by role_ids instead."
    }
  }
}

# A role given by id is read for its permissions, which the privileged guard needs. A role that is
# not there fails the plan with Graph's 404 for its id.
data "msgraph_resource" "role_by_id" {
  for_each = { for k, c in local.assignments : k => c.role_id if c.role_source == "id" }

  url         = "${local.roles_url}/${each.value}"
  api_version = var.api_version

  response_export_values = {
    permissions = "rolePermissions[].allowedResourceActions[]"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }
}

# Scopes such as device groups are made in their workload and read here by display name.
data "msgraph_resource" "custom_app_scopes" {
  count = length(local.scope_names) > 0 ? 1 : 0

  url         = local.scopes_url
  api_version = var.api_version

  response_export_values = {
    scopes = "value[].{id: id, type: type, name: displayName}"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition = alltrue([
        for n in local.scope_names : length([for s in(self.output.scopes == null ? [] : self.output.scopes) : s if s.name == n]) == 1
      ])
      error_message = "These scope_names match no Unified RBAC scope, or more than one: ${join(", ", [for n in local.scope_names : "\"${n}\"" if length([for s in(self.output.scopes == null ? [] : self.output.scopes) : s if s.name == n]) != 1])}. Scopes are made in their workload (device groups in Defender for Endpoint, for example); give an ambiguous one by app_scope_ids."
    }
  }
}

# Every principal's type, in one call. An id that is not in the directory is left out of the answer.
data "msgraph_resource_action" "principals" {
  count = var.check_principals && local.any_principals ? 1 : 0

  resource_url = "directoryObjects"
  action       = "getByIds"
  method       = "POST"
  api_version  = var.api_version
  body         = { ids = local.principal_ids }

  response_export_values = {
    objects = "value[].{id: id, type: \"@odata.type\"}"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }
}

# Graph changes an assignment only when sent the whole of it, and the provider's PATCH sends just what
# changed. So a changed assignment is replaced, the new one made before the old one goes.
resource "terraform_data" "role_assignment_body" {
  for_each = local.assignments

  input = local.assignment_bodies[each.key]
}

resource "msgraph_resource" "role_assignment" {
  for_each = local.assignments

  url         = local.assignments_url
  api_version = var.api_version
  body        = local.assignment_bodies[each.key]

  update_method           = "PATCH"
  ignore_missing_property = true

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    create_before_destroy = true
    replace_triggered_by  = [terraform_data.role_assignment_body[each.key]]

    precondition {
      condition     = !var.check_principals || length(local.missing_principals[each.key]) == 0
      error_message = "role_assignments \"${each.value.label}\" names principals that are not in the directory: ${join(", ", local.missing_principals[each.key])}."
    }

    precondition {
      condition     = !var.check_principals || length(local.wrong_type_principals[each.key]) == 0
      error_message = "role_assignments \"${each.value.label}\" names principals that are not users or groups: ${join(", ", local.wrong_type_principals[each.key])}. Unified RBAC assigns users and groups."
    }

    # The privileged guard. Unified RBAC has no conditions and no PIM, so the module holds the line
    # at plan: a privileged role goes to groups, where PIM for Groups can make it just in time, and
    # never to every data source, which would take in services added later without review.
    precondition {
      condition     = !local.guard_applied[each.key] || !each.value.all_data_sources
      error_message = "role_assignments \"${each.value.label}\" gives a privileged role over all_data_sources. Name the data sources instead, or set constrain_privileged = false on the entry."
    }

    precondition {
      condition     = !local.guard_applied[each.key] || !var.check_principals || length(local.non_group_principals[each.key]) == 0
      error_message = "role_assignments \"${each.value.label}\" gives a privileged role to principals that are not groups: ${join(", ", local.non_group_principals[each.key])}. Assign a group, and make membership eligible through PIM for Groups, or set constrain_privileged = false on the entry."
    }
  }
}
