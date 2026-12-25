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

A tiered SOC on Unified RBAC, written in YAML with a file per tier in [`urbac/`](./urbac). Each file
holds a security group, a custom role and the assignment that joins them, so adding a tier is adding
a file. Terraform reads the folder with `yamldecode` and passes it to the module; the same key in two
files fails the plan.

The files also show each way to say where a role applies:

| File | Input | Where the role applies |
| ---- | ----- | ---------------------- |
| [`soc-tier1.yaml`](./urbac/soc-tier1.yaml), [`soc-tier2.yaml`](./urbac/soc-tier2.yaml), [`settings-admins.yaml`](./urbac/settings-admins.yaml) | `data_sources` | The services named |
| [`security-managers.yaml`](./urbac/security-managers.yaml) | `all_data_sources` | Every service, including any Microsoft adds later |
| [`cloud-posture.yaml`](./urbac/cloud-posture.yaml) | `app_scope_ids` | A Graph `appScopeId`, sent as written |

For a scope made under Permissions, Microsoft Defender XDR, Scopes in the Defender portal, use
`scope_names` with its name there. It is not in the files because the scope has to exist first.

The settings admin role is privileged, since it manages settings, so the guard checks it goes to a
group. List users under `pim` in `settings-admins.yaml` and they become eligible for that group
through PIM for Groups, activating for at most four hours with MFA and a reason. Left empty, nobody
holds the role.

The groups start empty, so nobody gains access until you add members. Every service in
`data_sources` must use Unified RBAC in the tenant (Settings, Microsoft Defender XDR, Permissions
and roles). Runs as a service principal with Microsoft Graph `RoleManagement.ReadWrite.Defender`,
`Directory.Read.All` and `Group.Create`; PIM for Groups also needs
`PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup` and `RoleManagementPolicy.ReadWrite.AzureADGroup`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

`urbac/soc-tier1.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/urbac.schema.json
groups:
  sg-ldo-dev-urbac-soc-tier1:
    description: "SOC tier 1: triage alerts."

role_definitions:
  LDO SOC Tier 1:
    description: Triage alerts and read hunting data.
    permissions:
      - microsoft.xdr/secops/securitydata/alerts/manage
      - microsoft.xdr/secops/rawdata/huntingschema/read

role_assignments:
  soc_tier1:
    role_definition_keys: [LDO SOC Tier 1]
    groups: [sg-ldo-dev-urbac-soc-tier1]
    data_sources: [Mde, Mdi, Mdo, Mda]
```

`urbac/soc-tier2.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/urbac.schema.json
groups:
  sg-ldo-dev-urbac-soc-tier2:
    description: "SOC tier 2: investigate and respond."

role_definitions:
  LDO SOC Tier 2:
    description: Investigate, respond and run basic live response.
    permissions:
      - microsoft.xdr/secops/securitydata/alerts/manage
      - microsoft.xdr/secops/securitydata/response/manage
      - microsoft.xdr/secops/securitydata/liveresponse-basic/manage
      - microsoft.xdr/secops/rawdata/huntingschema/read

role_assignments:
  soc_tier2:
    role_definition_keys: [LDO SOC Tier 2]
    groups: [sg-ldo-dev-urbac-soc-tier2]
    data_sources: [Mde, Mdi, Mdo, Mda]
```

`urbac/settings-admins.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/urbac.schema.json
groups:
  sg-ldo-dev-urbac-admins:
    description: Defender settings admins. Membership is eligible only, through PIM for Groups.
    pim:
      # Object ids of the users who can activate membership. Left empty, nobody holds the role.
      eligible_user_ids: []
      eligible_for: P180D
      activation_maximum: PT4H

role_definitions:
  LDO Defender Settings Admin:
    description: Read and manage core security settings.
    permissions:
      - microsoft.xdr/configuration/security/core/read
      - microsoft.xdr/configuration/security/core/manage

role_assignments:
  defender_admins:
    role_definition_keys: [LDO Defender Settings Admin]
    groups: [sg-ldo-dev-urbac-admins]
    data_sources: [Mde, Mdi, Mdo, Mda]
    constrain_privileged: true
```

`main.tf`

```hcl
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
| <a name="module_pim_eligibility"></a> [pim\_eligibility](#module\_pim\_eligibility) | libre-devops/group/azuread | ~> 4.1 |
| <a name="module_pim_role_settings"></a> [pim\_role\_settings](#module\_pim\_role\_settings) | libre-devops/entra-pim-role-settings/msgraph | ~> 1.1 |
| <a name="module_xdr_urbac_role_assignment"></a> [xdr\_urbac\_role\_assignment](#module\_xdr\_urbac\_role\_assignment) | ../.. | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

No inputs.

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_guarded_assignments"></a> [guarded\_assignments](#output\_guarded\_assignments) | The assignments the privileged guard checked. |
| <a name="output_role_assignments"></a> [role\_assignments](#output\_role\_assignments) | Each assignment, with its role, principals and appScopeIds. |
| <a name="output_role_definitions"></a> [role\_definitions](#output\_role\_definitions) | Each custom role, with its id, permissions and whether it is privileged. |
<!-- END_TF_DOCS -->
