locals {
  roles_url       = "roleManagement/defender/roleDefinitions"
  assignments_url = "roleManagement/defender/roleAssignments"
  scopes_url      = "roleManagement/defender/customAppScopes"

  # The provider looks for these in every answer from Graph. An expression that also fits one that worked
  # would send a create again, and leave an assignment that is in nobody's state. So each has to come
  # after a status of 400 or more. One that names the RESPONSE itself is used as it is.
  retry = length(coalesce(var.retry_error_message_regex, [])) == 0 ? null : {
    error_message_regex = [
      for expression in var.retry_error_message_regex :
      strcontains(expression, "RESPONSE") ? expression : "(?s)RESPONSE [45][0-9]{2}: .*(?:${expression})"
    ]
  }

  # One assignment per role of each entry. Keys ("label|rN") and role_source are known at plan
  # even when a role id or principal id is computed: computed values live only in the map values
  # and are read in the resource body, never in for_each.
  combinations = flatten([
    for label, a in var.role_assignments : [
      for ri, role in concat(
        [for n in a.role_names : { source = "name", name = n, id = null, def_key = null }],
        [for i in a.role_ids : { source = "id", name = null, id = i, def_key = null }],
        [for d in a.role_definition_keys : { source = "key", name = null, id = null, def_key = d }],
        ) : {
        key                  = "${label}|r${ri}"
        label                = label
        role_source          = role.source
        role_name            = role.name
        role_id              = role.id
        role_def_key         = role.def_key
        role_count           = length(a.role_names) + length(a.role_ids) + length(a.role_definition_keys)
        principal_ids        = a.principal_ids
        data_sources         = a.data_sources
        all_data_sources     = a.all_data_sources
        scope_names          = a.scope_names
        app_scope_ids        = a.app_scope_ids
        display_name         = a.display_name
        constrain_privileged = a.constrain_privileged
      }
    ]
  ])

  assignments = { for c in local.combinations : c.key => c }

  # An entry with one role keeps its name; with several, each assignment adds its role.
  display_names = {
    for k, c in local.assignments : k => c.role_count == 1 ? coalesce(c.display_name, c.label) : format(
      "%s (%s)", coalesce(c.display_name, c.label), coalesce(c.role_def_key, c.role_name, c.role_id)
    )
  }

  role_names  = toset(flatten([for a in values(var.role_assignments) : a.role_names]))
  scope_names = toset(flatten([for a in values(var.role_assignments) : a.scope_names]))

  # Every role an assignment uses, as an id. Conditionals, not lookups in a merged map, so a key
  # only resolves the branch it needs.
  role_definition_ids = {
    for k, c in local.assignments : k => (
      c.role_source == "key" ? msgraph_resource.role_definition[c.role_def_key].id : (
        c.role_source == "name" ? data.msgraph_resource.role_by_name[c.role_name].output.id : c.role_id
      )
    )
  }

  # The permissions of each assignment's role, for the privileged guard: from the input for a role
  # this call creates, and from Graph for the rest.
  role_permissions = {
    for k, c in local.assignments : k => (
      c.role_source == "key" ? local.sent_permissions[c.role_def_key] : (
        c.role_source == "name" ? (
          data.msgraph_resource.role_by_name[c.role_name].output.permissions == null ? [] : data.msgraph_resource.role_by_name[c.role_name].output.permissions
          ) : (
          data.msgraph_resource.role_by_id[k].output.permissions == null ? [] : data.msgraph_resource.role_by_id[k].output.permissions
        )
      )
    )
  }

  # A `*` in an action string matches any run of characters. Action strings are validated to
  # [a-z0-9*._-] and slashes, so a dot is the only other character to escape.
  privileged_regexes = [for p in local.privileged_permissions : "^${replace(replace(p, ".", "\\."), "*", ".*")}$"]

  # Privileged when a permission falls inside a privileged pattern, or is a wildcard that covers one.
  is_privileged = {
    for k, perms in local.role_permissions : k => anytrue(flatten([
      for a in perms : [
        for i, p in local.privileged_permissions :
        length(regexall(local.privileged_regexes[i], a)) > 0 || length(regexall("^${replace(replace(a, ".", "\\."), "*", ".*")}$", p)) > 0
      ]
    ]))
  }

  # null: guard privileged roles. true: always. false: never.
  guard_applied = {
    for k, c in local.assignments : k => c.constrain_privileged == null ? local.is_privileged[k] : c.constrain_privileged
  }

  # Unified RBAC scopes by display name, as Graph's appScopeIds (/<type>/<id>). Grouped, so two
  # scopes with one name are caught by the postcondition on the lookup rather than a duplicate key.
  scope_list = length(data.msgraph_resource.custom_app_scopes) == 0 ? [] : (
    data.msgraph_resource.custom_app_scopes[0].output.scopes == null ? [] : data.msgraph_resource.custom_app_scopes[0].output.scopes
  )
  scope_ids_by_name = { for s in local.scope_list : s.name => "/${s.type}/${s.id}"... }

  app_scope_ids = {
    for k, c in local.assignments : k => sort(distinct(concat(
      c.all_data_sources ? ["/"] : [],
      c.data_sources,
      [for n in c.scope_names : local.scope_ids_by_name[n][0]],
      c.app_scope_ids,
    )))
  }

  # Without @odata.type, which Graph's Defender provider refuses here although its reference shows it.
  assignment_bodies = {
    for k, c in local.assignments : k => {
      displayName      = local.display_names[k]
      roleDefinitionId = local.role_definition_ids[k]
      principalIds     = sort(c.principal_ids)
      appScopeIds      = local.app_scope_ids[k]
    }
  }

  # Principal types from directoryObjects/getByIds, as user, group, servicePrincipal and so on.
  principal_ids  = distinct(flatten([for a in values(var.role_assignments) : a.principal_ids]))
  any_principals = anytrue([for a in values(var.role_assignments) : length(a.principal_ids) > 0])
  principal_list = length(data.msgraph_resource_action.principals) == 0 ? [] : (
    data.msgraph_resource_action.principals[0].output.objects == null ? [] : data.msgraph_resource_action.principals[0].output.objects
  )
  principal_types = { for o in local.principal_list : o.id => trimprefix(o.type, "#microsoft.graph.") }

  missing_principals = {
    for k, c in local.assignments : k => [for p in c.principal_ids : p if !contains(keys(local.principal_types), p)]
  }
  wrong_type_principals = {
    for k, c in local.assignments : k => [
      for p in c.principal_ids : "${p} (${lookup(local.principal_types, p, "")})" if contains(keys(local.principal_types), p) && !contains(["user", "group"], lookup(local.principal_types, p, ""))
    ]
  }
  non_group_principals = {
    for k, c in local.assignments : k => [for p in c.principal_ids : p if lookup(local.principal_types, p, "") != "group"]
  }
}
