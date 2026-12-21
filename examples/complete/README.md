<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

A tiered SOC on Unified RBAC: three custom roles (SOC tier 1, SOC tier 2 and a Defender settings
admin), a security group for each, and an assignment per tier over the data sources you pick.

The admin role is privileged, since it manages settings, so it is assigned in a second call by
role id, the way a team that does not own the roles would, and the guard checks it goes to a group.
Set `admin_user_ids` and those users become eligible for the admin group through PIM for Groups,
activating for at most four hours with MFA and a reason. Left empty, nobody holds the admin role.

The groups start empty, so nobody gains access until you add members. Every data source in
`data_sources` must use Unified RBAC in the tenant (Settings, Microsoft Defender XDR, Permissions
and roles). Runs as a service principal with Microsoft Graph `RoleManagement.ReadWrite.Defender`,
`Directory.Read.All` and `Group.ReadWrite.All`; PIM for Groups also needs
`PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup` and `RoleManagementPolicy.ReadWrite.AzureADGroup`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) | >= 3.0.0, < 4.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azuread"></a> [azuread](#provider\_azuread) | >= 3.0.0, < 4.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_groups"></a> [groups](#module\_groups) | libre-devops/group/azuread | ~> 4.1 |
| <a name="module_pim"></a> [pim](#module\_pim) | libre-devops/group/azuread | ~> 4.1 |
| <a name="module_xdr_urbac_admins"></a> [xdr\_urbac\_admins](#module\_xdr\_urbac\_admins) | ../.. | n/a |
| <a name="module_xdr_urbac_role_assignment"></a> [xdr\_urbac\_role\_assignment](#module\_xdr\_urbac\_role\_assignment) | ../.. | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_admin_user_ids"></a> [admin\_user\_ids](#input\_admin\_user\_ids) | Object ids of the users to make eligible for the admin group, with its PIM policy. Empty skips PIM for Groups, which needs the PrivilegedEligibilitySchedule and RoleManagementPolicy permissions for groups. | `list(string)` | `[]` | no |
| <a name="input_data_sources"></a> [data\_sources](#input\_data\_sources) | The Defender services the roles apply to. Each must use Unified RBAC in the tenant. | `list(string)` | <pre>[<br/>  "Mde",<br/>  "Mdi",<br/>  "Mdo",<br/>  "Mda"<br/>]</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Short product code used in names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_guarded_assignments"></a> [guarded\_assignments](#output\_guarded\_assignments) | The assignments the privileged guard checked. |
| <a name="output_role_assignments"></a> [role\_assignments](#output\_role\_assignments) | Each assignment, with its role, principals and appScopeIds. |
| <a name="output_role_definitions"></a> [role\_definitions](#output\_role\_definitions) | Each custom role, with its id, permissions and whether it is privileged. |
<!-- END_TF_DOCS -->
