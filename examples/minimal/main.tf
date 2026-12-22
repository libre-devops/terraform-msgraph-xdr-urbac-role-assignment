data "azuread_client_config" "current" {}

locals {
  urbac = yamldecode(file("${path.module}/urbac/posture.yaml"))
}

# The group that holds the role. Members are left to you: add people, or make them eligible through
# PIM for Groups, as the complete example does.
module "groups" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  groups = {
    for name, group in local.urbac.groups : name => merge(group, { owners = [data.azuread_client_config.current.object_id] })
  }
}

# The YAML uses the module's input names, so it passes straight in. Only the ids of the groups made
# above are added.
module "xdr_urbac_role_assignment" {
  source = "../.."

  role_definitions = local.urbac.role_definitions

  role_assignments = {
    for label, assignment in local.urbac.role_assignments : label => merge(assignment, {
      principal_ids = [for name in assignment.groups : module.groups.group_object_ids[name]]
    })
  }
}
