variable "additional_known_permissions" {
  description = <<DESC
Permissions to treat as known, on top of the list in permissions.tf, for ones you have confirmed in
your tenant. They no longer draw the warning about unknown permissions. One that Graph refuses still
fails the plan, and one that Graph drops still warns.
DESC
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for p in var.additional_known_permissions : can(regex("^microsoft\\.xdr(/[a-z0-9*._-]+)+$", p))])
    error_message = "Each additional_known_permissions entry must be an action string such as microsoft.xdr/secops/securitydata/alerts/manage: lower case, starting microsoft.xdr/."
  }
}

variable "api_version" {
  description = <<DESC
Microsoft Graph API version for every call. Defender Unified RBAC is beta only, so the default is
beta; move to v1.0 when Microsoft promotes the API.
DESC
  type        = string
  default     = "beta"

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "check_principals" {
  description = <<DESC
Look up every principal with directoryObjects/getByIds before assigning, so an id that does not
exist, or is not a user or group, fails the plan with its name. The privileged guard uses the same
lookup to see that a privileged role goes only to groups. Needs Directory.Read.All. Set false to
skip the lookup; the guard then checks data sources only.
DESC
  type        = bool
  default     = true
  nullable    = false
}

variable "privileged_permissions" {
  description = <<DESC
The Unified RBAC permissions that make a role privileged, as action strings. A `*` matches any run
of characters, slashes included. A role is privileged when one of its permissions falls inside one
of these, or is a wildcard that covers one of these. The default covers managing Authorization and
settings, which lets the holder create roles and grant them, so a privileged role can hand out
itself and more. Extend it to treat more permissions as privileged.
DESC
  type        = list(string)
  default     = ["microsoft.xdr/configuration/*/manage"]
  nullable    = false

  validation {
    condition     = alltrue([for p in var.privileged_permissions : can(regex("^microsoft\\.xdr(/[a-z0-9*._-]+)+$", p))])
    error_message = "Each privileged_permissions entry must be an action string such as microsoft.xdr/configuration/*/manage: lower case, starting microsoft.xdr/."
  }
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the
error code and the message of an answer that failed, such as "does not exist". One that fits a 404
makes a refresh of something deleted outside Terraform wait until the read timeout.
DESC
  type        = list(string)
  default     = null
}

variable "role_assignments" {
  description = <<DESC
The Unified RBAC assignments to make, keyed by a label of your choosing. The label names the
assignment in the portal unless display_name is set, and keeps its address stable in state.

An entry assigns one or more roles to its principals over the data sources and scopes it names.
Graph holds every principal and scope of an assignment in one object, so an entry becomes one
assignment per role, keyed `label|rN`.

- principal_ids: object ids of the users and groups to assign. Prefer groups, made eligible
  through PIM for Groups for anything privileged.
- role_names: existing custom roles, by display name, looked up at plan.
- role_ids: role definition ids, used as given.
- role_definition_keys: roles from role_definitions in this call, by key.
- data_sources: the Defender services the roles apply to: Mde (Endpoint), Mdi (Identity),
  Mdo (Office 365), Mda (Cloud Apps), Mdc (Cloud) and SecureScoreExternal.
- all_data_sources: every data source, now and in future. Leave data_sources empty with it.
- scope_names: scopes made in the Defender portal, by display name, looked up at plan.
- app_scope_ids: Graph appScopeIds used as given, for a scope or data source the inputs above do
  not cover.
- display_name: the name in the portal. Default the label; an entry with several roles adds the
  role to each name.
- constrain_privileged: null applies the privileged guard when the role is privileged (see
  privileged_permissions), true always applies it, false never does. The guard fails the plan when
  a guarded assignment covers all_data_sources or has a principal that is not a group.
DESC
  type = map(object({
    principal_ids        = optional(list(string), [])
    role_names           = optional(list(string), [])
    role_ids             = optional(list(string), [])
    role_definition_keys = optional(list(string), [])
    data_sources         = optional(list(string), [])
    all_data_sources     = optional(bool, false)
    scope_names          = optional(list(string), [])
    app_scope_ids        = optional(list(string), [])
    display_name         = optional(string)
    constrain_privileged = optional(bool)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for a in values(var.role_assignments) : length(a.role_names) + length(a.role_ids) + length(a.role_definition_keys) > 0])
    error_message = "Every role_assignments entry must set at least one of role_names, role_ids or role_definition_keys."
  }

  validation {
    condition     = alltrue(flatten([for a in values(var.role_assignments) : [for k in a.role_definition_keys : contains(keys(var.role_definitions), k)]]))
    error_message = "A role_assignments entry names a role_definition_keys entry that is not in role_definitions."
  }

  validation {
    condition     = alltrue([for a in values(var.role_assignments) : a.all_data_sources || length(a.data_sources) + length(a.scope_names) + length(a.app_scope_ids) > 0])
    error_message = "Every role_assignments entry must say where it applies: data_sources, all_data_sources, scope_names or app_scope_ids."
  }

  validation {
    condition     = alltrue([for a in values(var.role_assignments) : !(a.all_data_sources && length(a.data_sources) > 0)])
    error_message = "all_data_sources covers every data source, so leave data_sources empty with it."
  }

  validation {
    condition     = alltrue(flatten([for a in values(var.role_assignments) : [for d in a.data_sources : contains(["Mde", "Mdi", "Mdo", "Mda", "Mdc", "SecureScoreExternal"], d)]]))
    error_message = "data_sources takes Mde, Mdi, Mdo, Mda, Mdc and SecureScoreExternal. Give any other appScopeId in app_scope_ids."
  }

  validation {
    condition     = alltrue([for a in values(var.role_assignments) : !contains(a.app_scope_ids, "/")])
    error_message = "app_scope_ids holds \"/\", which is every data source now and in future: set all_data_sources = true instead, so the privileged guard can see it."
  }

  validation {
    condition     = alltrue([for a in values(var.role_assignments) : length(distinct(a.principal_ids)) == length(a.principal_ids)])
    error_message = "A role_assignments entry lists the same principal twice."
  }

  validation {
    condition = alltrue(flatten([
      for a in values(var.role_assignments) : [
        for id in concat(a.principal_ids, a.role_ids) : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
      ]
    ]))
    error_message = "principal_ids and role_ids must be object ids (GUIDs)."
  }
}

variable "role_definitions" {
  description = <<DESC
Unified RBAC custom roles to create, keyed by display name. Assignments in the same call use a
role through role_definition_keys.

- permissions: the action strings the role grants, such as
  microsoft.xdr/secops/securitydata/alerts/manage. A `*` stands for any part of the path, and
  takes in permissions Microsoft adds later.
- description: free text shown in the portal.
DESC
  type = map(object({
    permissions = list(string)
    description = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.role_definitions) : length(trimspace(k)) > 0])
    error_message = "A role_definitions key is the role's display name, so it cannot be empty."
  }

  validation {
    condition     = alltrue([for d in values(var.role_definitions) : length(d.permissions) > 0 && length(distinct(d.permissions)) == length(d.permissions)])
    error_message = "Each role definition needs at least one permission, and none twice."
  }

  validation {
    condition     = alltrue(flatten([for d in values(var.role_definitions) : [for p in d.permissions : can(regex("^microsoft\\.xdr(/[a-z0-9*._-]+)+$", p))]]))
    error_message = "Each permission must be an action string such as microsoft.xdr/secops/securitydata/alerts/manage: lower case, starting microsoft.xdr/."
  }

  validation {
    condition     = alltrue(flatten([for d in values(var.role_definitions) : [for p in d.permissions : !contains(local.refused_permissions, p)]]))
    error_message = "Graph refuses these as not a valid permission: ${join(", ", distinct(flatten([for d in values(var.role_definitions) : [for p in d.permissions : p if contains(local.refused_permissions, p)]])))}. permissions.tf lists the ones it accepts, such as microsoft.xdr/securityposture/*/read."
  }
}

variable "timeouts" {
  description = "Timeouts for each call's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default  = {}
  nullable = false
}
