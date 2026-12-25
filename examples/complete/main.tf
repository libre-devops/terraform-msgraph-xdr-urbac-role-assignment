data "azuread_client_config" "current" {}

locals {
  files = [for f in fileset("${path.module}/urbac", "**/*.{yaml,yml}") : yamldecode(file("${path.module}/urbac/${f}"))]

  # Every file's groups, roles and assignments, gathered into one map of each. The same key in two
  # files fails the plan, where merge() would quietly keep the last.
  urbac = {
    for section in ["groups", "role_definitions", "role_assignments"] : section => {
      for entry in flatten([
        for f in local.files : [for key, value in try(f[section], {}) : { key = key, value = value }]
      ]) : entry.key => entry.value
    }
  }

  pim = { for name, group in local.urbac.groups : name => group.pim if length(try(group.pim.eligible_user_ids, [])) > 0 }
}

# The groups start empty: add analysts to the tier groups, and list eligible admins under pim.
module "groups" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  groups = {
    for name, group in local.urbac.groups : name => {
      description = group.description
      owners      = [data.azuread_client_config.current.object_id]
    }
  }
}

# Unified RBAC has no PIM of its own, so just-in-time access comes from PIM for Groups: who may become
# a member of the group that holds the role, and what activating it takes.
module "pim_eligibility" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  eligible_group_assignments = merge([
    for name, pim in local.pim : {
      for user in pim.eligible_user_ids : "${name}-${user}" => {
        group_id        = module.groups.group_object_ids[name]
        principal_id    = user
        assignment_type = "member"
        duration        = pim.eligible_for
        justification   = "Eligible for ${name}."
      }
    }
  ]...)
}

module "pim_role_settings" {
  source  = "libre-devops/entra-pim-role-settings/msgraph"
  version = "~> 1.1"

  groups = {
    for name, pim in local.pim : name => {
      group_id = module.groups.group_object_ids[name]
      activation = {
        maximum_duration      = pim.activation_maximum
        require_mfa           = true
        require_justification = true
      }
      eligible_assignment = { allow_permanent = false, maximum_duration = pim.eligible_for }
      active_assignment   = { allow_permanent = false, maximum_duration = "P15D" }
    }
  }
}

# The YAML uses the module's input names, so it passes straight in. Only the ids of the groups made
# above are added.
module "xdr_urbac_role_assignment" {
  source = "../.."

  role_definitions = local.urbac.role_definitions

  role_assignments = {
    for label, assignment in local.urbac.role_assignments : label => merge(assignment, {
      principal_ids = concat(
        [for name in try(assignment.groups, []) : module.groups.group_object_ids[name]],
        try(assignment.principal_ids, []),
      )
    })
  }
}
