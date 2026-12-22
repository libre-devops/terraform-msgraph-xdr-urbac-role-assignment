data "azuread_client_config" "current" {}

locals {
  name = "${var.short}-${terraform.workspace}"
}

# The group that holds the role. Members are left to you: add people, or make them eligible through
# PIM for Groups, as the complete example does.
module "groups" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  groups = {
    "sg-${local.name}-urbac-posture" = {
      description = "Reads Defender security posture."
      owners      = [data.azuread_client_config.current.object_id]
    }
  }
}

# One custom role, assigned to the group over Defender for Cloud.
module "xdr_urbac_role_assignment" {
  source = "../.."

  role_definitions = {
    "${local.name} Posture Reader" = {
      description = "Reads vulnerability management data."
      permissions = ["microsoft.xdr/securityposture/posturemanagement/vulnerabilitymanagement/read"]
    }
  }

  role_assignments = {
    posture_readers = {
      role_definition_keys = ["${local.name} Posture Reader"]
      principal_ids        = [module.groups.group_object_ids["sg-${local.name}-urbac-posture"]]
      data_sources         = ["Mdc"]
    }
  }
}
