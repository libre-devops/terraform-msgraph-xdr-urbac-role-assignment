<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

One YAML file, [`urbac/posture.yaml`](./urbac/posture.yaml), read with `yamldecode`: a custom role
that reads vulnerability management data, assigned over Defender for Cloud to a new security group. The group starts empty, so nobody gains access until you add members. Defender for Cloud
uses Unified RBAC from the start, so this applies in a tenant that has not turned it on for other
workloads. Runs as a service principal with Microsoft Graph `RoleManagement.ReadWrite.Defender`,
`Directory.Read.All` and `Group.ReadWrite.All`. Destroying it removes the assignment, the role and
the group.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

`urbac/posture.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/urbac.schema.json
groups:
  sg-ldo-dev-urbac-posture:
    description: Reads Defender security posture.

role_definitions:
  LDO Posture Reader:
    description: Reads vulnerability management data.
    permissions:
      - microsoft.xdr/securityposture/posturemanagement/vulnerabilitymanagement/read

role_assignments:
  posture_readers:
    role_definition_keys: [LDO Posture Reader]
    groups: [sg-ldo-dev-urbac-posture]
    data_sources: [Mdc]
```

`main.tf`

```hcl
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
| <a name="output_role_assignments"></a> [role\_assignments](#output\_role\_assignments) | Each assignment, with its role, principals and appScopeIds. |
| <a name="output_role_definition_ids"></a> [role\_definition\_ids](#output\_role\_definition\_ids) | Map of custom role name to its role definition id. |
<!-- END_TF_DOCS -->
