data "azuread_client_config" "current" {}

locals {
  name   = "${var.short}-${terraform.workspace}"
  admins = "sg-${local.name}-urbac-admins"

  groups = {
    "sg-${local.name}-urbac-soc-tier1" = "SOC tier 1: triage alerts."
    "sg-${local.name}-urbac-soc-tier2" = "SOC tier 2: investigate and respond."
    (local.admins)                     = "Defender settings admins. Membership is eligible only, through PIM for Groups."
  }
}

# One group per tier. They start empty: add analysts to the tier groups, and make admins eligible
# for the admin group with admin_user_ids.
module "groups" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  groups = {
    for name, description in local.groups : name => {
      description = description
      owners      = [data.azuread_client_config.current.object_id]
    }
  }
}

# Admins activate membership of the admin group just in time, with MFA and a reason, for at most
# four hours. Unified RBAC has no PIM of its own, so this is where it comes from.
module "pim" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  eligible_group_assignments = {
    for user in var.admin_user_ids : "admin-${user}" => {
      group_id        = module.groups.group_object_ids[local.admins]
      principal_id    = user
      assignment_type = "member"
      duration        = "P180D"
      justification   = "Eligible for Defender settings administration."
    }
  }

  role_management_policies = {
    for k, v in {
      admins = {
        group_id = module.groups.group_object_ids[local.admins]
        role_id  = "member"
        activation_rules = {
          maximum_duration                   = "PT4H"
          require_justification              = true
          require_multifactor_authentication = true
        }
        eligible_assignment_rules = { expiration_required = true, expire_after = "P180D" }
        active_assignment_rules   = { expiration_required = true, expire_after = "P15D" }
      }
    } : k => v if length(var.admin_user_ids) > 0
  }
}

# The roles, defined once, with the two SOC tiers assigned in the same call.
module "xdr_urbac_role_assignment" {
  source = "../.."

  role_definitions = {
    "${local.name} SOC Tier 1" = {
      description = "Triage alerts and read hunting data."
      permissions = [
        "microsoft.xdr/secops/securitydata/alerts/manage",
        "microsoft.xdr/secops/rawdata/huntingschema/read",
      ]
    }
    "${local.name} SOC Tier 2" = {
      description = "Investigate, respond and run basic live response."
      permissions = [
        "microsoft.xdr/secops/securitydata/alerts/manage",
        "microsoft.xdr/secops/securitydata/response/manage",
        "microsoft.xdr/secops/securitydata/liveresponse-basic/manage",
        "microsoft.xdr/secops/rawdata/huntingschema/read",
      ]
    }
    "${local.name} Defender Settings Admin" = {
      description = "Read and manage core security settings."
      permissions = [
        "microsoft.xdr/configuration/security/read",
        "microsoft.xdr/configuration/security/manage",
      ]
    }
  }

  role_assignments = {
    soc_tier1 = {
      role_definition_keys = ["${local.name} SOC Tier 1"]
      principal_ids        = [module.groups.group_object_ids["sg-${local.name}-urbac-soc-tier1"]]
      data_sources         = var.data_sources
    }
    soc_tier2 = {
      role_definition_keys = ["${local.name} SOC Tier 2"]
      principal_ids        = [module.groups.group_object_ids["sg-${local.name}-urbac-soc-tier2"]]
      data_sources         = var.data_sources
    }
  }
}

# The privileged role, assigned by id in a second call, as a team that does not own the roles would.
# The guard checks it goes to a group and names its data sources.
module "xdr_urbac_admins" {
  source = "../.."

  role_assignments = {
    defender_admins = {
      role_ids      = [module.xdr_urbac_role_assignment.role_definition_ids["${local.name} Defender Settings Admin"]]
      principal_ids = [module.groups.group_object_ids[local.admins]]
      data_sources  = var.data_sources
    }
  }
}
