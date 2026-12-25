<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph XDR URBAC Role Assignment

Microsoft Defender XDR **Unified RBAC as code**: custom roles and the assignments that give them to
groups over chosen data sources and scopes, through the Microsoft Graph beta
[`roleManagement/defender`](https://learn.microsoft.com/en-us/graph/api/resources/rolemanagement?view=graph-rest-beta)
API with the [Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest)
provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-xdr-urbac-role-assignment/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-xdr-urbac-role-assignment/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-xdr-urbac-role-assignment?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-xdr-urbac-role-assignment/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-xdr-urbac-role-assignment)](./LICENSE)

---

## Overview

Unified RBAC is how the Defender portal grants permissions across Defender for Endpoint, Identity,
Office 365, Cloud Apps and Cloud. A custom role is a set of permissions; an assignment gives a role
to users and groups over the data sources and scopes it names. This module does both, the same way
[`role-assignment/azurerm`](https://registry.terraform.io/modules/libre-devops/role-assignment/azurerm/latest)
does for Azure RBAC: define a role and assign it in one call, or assign roles made elsewhere by
name or id.

Unified RBAC has no conditions and no PIM, so a privileged guard is on by default instead. A role
that can manage Authorization and settings (which includes granting roles) is privileged, and the
plan fails if a privileged role goes to anything but groups, or over every data source. Pair the
group with PIM for Groups, from
[`group/azuread`](https://registry.terraform.io/modules/libre-devops/group/azuread/latest) (who is
eligible) and
[`entra-pim-role-settings/msgraph`](https://registry.terraform.io/modules/libre-devops/entra-pim-role-settings/msgraph/latest)
(what activating takes), and privileged access becomes just in time.

## Usage

The inputs are plain Terraform maps. We recommend keeping them in YAML and passing them in with
`yamldecode`: roles are easier to read and review, a schema checks them in the editor and in CI, and
nobody needs to know Terraform to change one. The YAML uses the module's own input names, so it goes
straight in.

```yaml
# urbac/soc-tier2.yaml
# yaml-language-server: $schema=https://raw.githubusercontent.com/libre-devops/terraform-msgraph-xdr-urbac-role-assignment/main/schema/urbac.schema.json
role_definitions:
  SOC Tier 2:
    description: Investigate, respond and run basic live response.
    permissions:
      - microsoft.xdr/secops/securitydata/alerts/manage
      - microsoft.xdr/secops/securitydata/response/manage
      - microsoft.xdr/secops/securitydata/liveresponse-basic/manage
      - microsoft.xdr/secops/rawdata/huntingschema/read

role_assignments:
  soc_tier2:
    role_definition_keys: [SOC Tier 2]
    principal_ids: ["11111111-1111-1111-1111-111111111111"] # the group's object id
    data_sources: [Mde, Mdi, Mdo]
```

```hcl
locals {
  urbac = yamldecode(file("${path.module}/urbac/soc-tier2.yaml"))
}

module "xdr_urbac_role_assignment" {
  source  = "libre-devops/xdr-urbac-role-assignment/msgraph"
  version = "~> 5.0"

  role_definitions = local.urbac.role_definitions
  role_assignments = local.urbac.role_assignments
}
```

[`examples/minimal`](./examples/minimal) reads one file, and creates the group too.
[`examples/complete`](./examples/complete) reads a folder with a file per tier.

The same in Terraform alone:

```hcl
module "xdr_urbac_role_assignment" {
  source  = "libre-devops/xdr-urbac-role-assignment/msgraph"
  version = "~> 5.0"

  role_definitions = {
    "SOC Tier 2" = {
      description = "Investigate, respond and run basic live response."
      permissions = [
        "microsoft.xdr/secops/securitydata/alerts/manage",
        "microsoft.xdr/secops/securitydata/response/manage",
        "microsoft.xdr/secops/securitydata/liveresponse-basic/manage",
        "microsoft.xdr/secops/rawdata/huntingschema/read",
      ]
    }
  }

  role_assignments = {
    soc_tier2 = {
      role_definition_keys = ["SOC Tier 2"]
      principal_ids        = [module.groups.group_object_ids["sg-ldo-prd-urbac-soc-tier2"]]
      data_sources         = ["Mde", "Mdi", "Mdo"]
    }
    settings_admins = {
      role_names    = ["Defender Settings Admin"]
      principal_ids = [module.groups.group_object_ids["sg-ldo-prd-urbac-admins"]]
      data_sources  = ["Mde", "Mdi"]
    }
  }
}
```

An entry becomes one assignment per role, keyed `label|rN`, holding every principal and scope of
the entry. The label names the assignment in the portal unless `display_name` is set.

| Input | Graph |
| ----- | ----- |
| `role_definitions` | `POST`, `PATCH`, `DELETE` on `roleManagement/defender/roleDefinitions` |
| `role_assignments` | `POST`, `DELETE` on `roleManagement/defender/roleAssignments`; a change makes the new assignment, then deletes the old |
| `role_names` | `GET roleDefinitions?$filter=displayName eq '...'` at plan, for the id and the permissions |
| `role_ids` | `GET roleDefinitions/{id}` at plan, for the permissions |
| `scope_names` | `GET customAppScopes` at plan, sent as `/<type>/<id>` |
| `data_sources` | `appScopeIds`: `Mde`, `Mdi`, `Mdo`, `Mda`, `Mdc`, `SecureScoreExternal` |
| `all_data_sources` | `appScopeIds = ["/"]`: every data source, now and in future |
| `principal_ids` | `POST directoryObjects/getByIds` at plan, for each principal's type |

## The privileged guard

A role is privileged when one of its permissions falls inside `privileged_permissions`, or is a
wildcard that covers one. The default is `microsoft.xdr/configuration/*/manage`: managing
Authorization and settings, which lets the holder create roles and grant them, so a privileged role
can hand out itself and more. For a guarded assignment the plan fails when:

- a principal is not a group. Assign a group and make membership eligible through PIM for Groups.
- it covers `all_data_sources`, which would take in services added later without review.

`constrain_privileged = false` on an entry lifts the guard, for a break-glass group for example;
`true` applies it to any role. The `guarded_assignments` output lists what it checked.

## What the plan refuses

- a role with no permissions, one twice, or one that is not an action string (`microsoft.xdr/...`,
  lower case)
- an assignment with no role, a `role_definition_keys` entry not in `role_definitions`, or nowhere
  to apply (no data source, scope or `all_data_sources`)
- `all_data_sources` together with `data_sources`, `/` in `app_scope_ids`, or a data source Graph
  does not list
- a role name Graph does not have or two roles share, a role id Graph does not have, or a scope
  name that matches no scope or more than one
- a principal that is not in the directory, or is not a user or group
- a custom role with a permission Graph refuses, such as `microsoft.xdr/securityposture/read`
- a privileged role to a principal that is not a group, or over every data source

It warns, without failing, when an entry has no principals, a custom role uses a wildcard (which
takes in permissions Microsoft adds later), a permission that is not in
[`permissions.tf`](./permissions.tf) or one that Graph drops, or `check_principals = false` leaves
the guard unable to see principal types.

## Checking the YAML before Terraform

Terraform drops a key it does not know, so a misspelt `scope_names` would go unnoticed.
[`schema/urbac.schema.json`](./schema/urbac.schema.json) refuses it, along with a permission that is
not in the known list, in the editor and in CI:

| Tool | Command |
| ---- | ------- |
| [ldo](https://github.com/libre-devops/ldo-cli) | `ldo yaml check urbac/ --schema urbac.schema.json --strict` |
| [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers) | `Test-LdoYaml -Path ./urbac -SchemaPath ./urbac.schema.json -Strict` |

`just yaml` runs both over the examples, as CI does on Linux and Windows.

## Before you use it

- **Beta.** Defender's provider is only in Graph beta and may change. See
  [what the beta API does](#what-the-beta-api-does) for the faults found so far.
- **Licence.** Defender for Endpoint, Identity, Office 365 and Cloud Apps come with Microsoft
  Defender XDR (Microsoft 365 E5 or equivalent). Defender for Cloud does not, which is why the
  minimal example uses it.
- **Run it as a service principal.** It needs Microsoft Graph `RoleManagement.ReadWrite.Defender`
  and, for the principal check, `Directory.Read.All`. A user signed in to the Azure CLI cannot get
  the Defender role permissions (Entra refuses with AADSTS65002, because the CLI's Graph permissions
  are fixed by Microsoft), so sign the CLI in as the service principal, or use the ARM_* and OIDC
  variables, as CI does. That identity can grant any Defender permission to anyone: treat its
  pipeline and state as Tier 0.
- **Turn Unified RBAC on per workload first**, in the Defender portal (System, Settings, Microsoft
  Defender XDR, Permissions and roles). Graph cannot do it. Defender for Cloud and Exposure
  Management use Unified RBAC from the start.
- **Groups or people.** `principal_ids` takes the object ids of either, and each has been assigned on a
  live tenant. A group is the better choice: people join and leave it without a change here, and only
  a group can be made eligible through PIM.
- **Role names need not be unique.** Unified RBAC lets two roles share a display name, and roles
  imported from the older Defender models often do. A `role_names` entry that matches more than one
  role fails the plan; give that role by `role_ids`.
- **Scopes are made in the Defender portal**, under Permissions, Microsoft Defender XDR, Scopes, and
  read here by name.
- **Device groups are
  [set up separately](https://learn.microsoft.com/en-us/defender-xdr/create-custom-rbac-roles#scoping-considerations-for-microsoft-defender-for-endpoint-device-groups)**,
  on their own page, where you choose which Entra groups can access each one. Graph's reference shows
  device groups among the scopes that `scope_names` can find, but on a live tenant it listed none.
- **Entra roles still count.** Security Administrator, Security Operator and Security Reader keep
  their Defender access with Unified RBAC on, so finish a move to Unified RBAC by taking those away
  or making them eligible only, with
  [`role-assignment/azuread`](https://registry.terraform.io/modules/libre-devops/role-assignment/azuread/latest).
- **Permission strings.** Graph has no list of them, and the portal's role editor shows them only by
  name. [`permissions.tf`](./permissions.tf) lists 45 that Graph takes and keeps, and the schema has
  the same 45. For a newer one you have confirmed, set
  `additional_known_permissions`, or the module warns, and add it to your copy of the schema, which
  refuses it.

## What the beta API does

Found by creating, changing and deleting roles and assignments on a live tenant between 22 and 25
December 2026.
Each is a fault or a gap in Graph beta, and may be fixed without notice.

| What Graph does | What you would see | What the module does |
| --------------- | ------------------ | -------------------- |
| Refuses an assignment that carries `@odata.type`, which its own [Defender example](https://learn.microsoft.com/en-us/graph/api/rbacapplicationmultiple-post-roleassignments?view=graph-rest-beta) includes | `400 The roleAssignment field is required` | Leaves it out |
| Refuses a `description` on an assignment, although the type has one | The same `400` | Has no input for it |
| Changes an assignment only when `PATCH` carries the whole of it, and has no `PUT`. The Terraform provider sends only what changed | `400 AppScopeIds must be provided` and the like | Replaces a changed assignment, making the new one before deleting the old, so nobody loses access. Its id changes |
| Stores three permissions under another name (below) | A change on every plan | Sends the stored name |
| Accepts two permissions and leaves them out of the role: `microsoft.xdr/securityposture/posturemanagement/applicationhandling/manage` and `.../baselineassessmentprofiles/manage`. Whether another licence changes this is not known | A role without the permission, and no error | Warns. The schema refuses them |
| Refuses `microsoft.xdr/*`, `microsoft.xdr/securityposture/*`, `microsoft.xdr/securityposture/read`, `microsoft.xdr/securityposture/posturemanagement/read` and `microsoft.xdr/securityposture/posturemanagement/remediationhandling/manage` | `400 ... is not a valid permission for storage` | Fails the plan |
| Returns `directoryScopeIds: ["/"]` on every assignment, even one over a single service | In a script that reads that field, every assignment looks tenant-wide | Uses `appScopeIds`, which holds what the assignment covers |
| Refuses `$expand=principals` on an assignment, although [its reference page](https://learn.microsoft.com/en-us/graph/api/resources/unifiedroleassignmentmultiple?view=graph-rest-beta) offers it | In a script, `400 Could not find a property named 'principals'` | Reads `principalIds`, and looks up what each id is with `directoryObjects/getByIds` |

| Permission sent | Permission stored |
| --------------- | ----------------- |
| `microsoft.xdr/configuration/security/manage` | `microsoft.xdr/configuration/security/core/manage` |
| `microsoft.xdr/configuration/security/read` | `microsoft.xdr/configuration/security/core/read` |
| `microsoft.xdr/secops/securitydata/read` | `microsoft.xdr/secops/securitydata/basics/read` |

The Terraform provider has a gap of its own: it does not send a value changed to null
([microsoft/terraform-provider-msgraph#170](https://github.com/microsoft/terraform-provider-msgraph/issues/170)),
so a description taken off a role would stay. The module sends an empty one, which clears it.

Not tested on a live tenant yet:

- `scope_names`, which needs a scope to exist first.
- What a person who holds a role can see and do. The tests read each role and assignment back from
  Graph, and nobody used the portal with one of these roles as their only access. Check that in your
  own tenant before you rely on it.

## Examples

- [`examples/minimal`](./examples/minimal): one YAML file with one custom role, assigned over
  Defender for Cloud to a new, empty group.
- [`examples/complete`](./examples/complete): a tiered SOC from a folder of YAML, a file per tier:
  five roles, a group for each, the ways to say where a role applies, and PIM for Groups on the
  privileged admin group.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `defender_role_names_its_permissions` | `msgraph_resource` | Name each permission in `allowedResourceActions` instead of using a wildcard, because a wildcard also grants the permissions Microsoft adds under it later. |
| `defender_assignment_names_its_services` | `msgraph_resource` | Name each service in `appScopeIds`, such as Mde or Mdi, instead of a slash (`all_data_sources` in the Libre DevOps module), because a slash also covers services Microsoft adds later. Ignore this for a role that only reads and is meant to see everything, or for an emergency access group. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just yaml` (the YAML files against the
schema; needs uv), `just policy` (the Terraform policies and their tests; needs tfpolicy), and
`just docs`. Releasing is also `just`: `just increment-release [patch|minor|major]` bumps, tags,
and publishes a GitHub release, and the Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_msgraph"></a> [msgraph](#provider\_msgraph) | >= 0.6.0, < 1.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [msgraph_resource.role_assignment](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource) | resource |
| [msgraph_resource.role_definition](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource) | resource |
| [terraform_data.role_assignment_body](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [msgraph_resource.custom_app_scopes](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |
| [msgraph_resource.role_by_id](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |
| [msgraph_resource.role_by_name](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |
| [msgraph_resource_action.principals](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource_action) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_additional_known_permissions"></a> [additional\_known\_permissions](#input\_additional\_known\_permissions) | Permissions to treat as known, on top of the list in permissions.tf, for ones you have confirmed in<br/>your tenant. They no longer draw the warning about unknown permissions. One that Graph refuses still<br/>fails the plan, and one that Graph drops still warns. | `list(string)` | `[]` | no |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | Microsoft Graph API version for every call. Defender Unified RBAC is beta only, so the default is<br/>beta; move to v1.0 when Microsoft promotes the API. | `string` | `"beta"` | no |
| <a name="input_check_principals"></a> [check\_principals](#input\_check\_principals) | Look up every principal with directoryObjects/getByIds before assigning, so an id that does not<br/>exist, or is not a user or group, fails the plan with its name. The privileged guard uses the same<br/>lookup to see that a privileged role goes only to groups. Needs Directory.Read.All. Set false to<br/>skip the lookup; the guard then checks data sources only. | `bool` | `true` | no |
| <a name="input_privileged_permissions"></a> [privileged\_permissions](#input\_privileged\_permissions) | The Unified RBAC permissions that make a role privileged, as action strings. A `*` matches any run<br/>of characters, slashes included. A role is privileged when one of its permissions falls inside one<br/>of these, or is a wildcard that covers one of these. The default covers managing Authorization and<br/>settings, which lets the holder create roles and grant them, so a privileged role can hand out<br/>itself and more. Extend it to treat more permissions as privileged. | `list(string)` | <pre>[<br/>  "microsoft.xdr/configuration/*/manage"<br/>]</pre> | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries<br/>(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the<br/>error code and the message of an answer that failed, such as "does not exist". One that fits a 404<br/>makes a refresh of something deleted outside Terraform wait until the read timeout. | `list(string)` | `null` | no |
| <a name="input_role_assignments"></a> [role\_assignments](#input\_role\_assignments) | The Unified RBAC assignments to make, keyed by a label of your choosing. The label names the<br/>assignment in the portal unless display\_name is set, and keeps its address stable in state.<br/><br/>An entry assigns one or more roles to its principals over the data sources and scopes it names.<br/>Graph holds every principal and scope of an assignment in one object, so an entry becomes one<br/>assignment per role, keyed `label|rN`.<br/><br/>- principal\_ids: object ids of the users and groups to assign. Prefer groups, made eligible<br/>  through PIM for Groups for anything privileged.<br/>- role\_names: existing custom roles, by display name, looked up at plan.<br/>- role\_ids: role definition ids, used as given.<br/>- role\_definition\_keys: roles from role\_definitions in this call, by key.<br/>- data\_sources: the Defender services the roles apply to: Mde (Endpoint), Mdi (Identity),<br/>  Mdo (Office 365), Mda (Cloud Apps), Mdc (Cloud) and SecureScoreExternal.<br/>- all\_data\_sources: every data source, now and in future. Leave data\_sources empty with it.<br/>- scope\_names: scopes made in the Defender portal, by display name, looked up at plan.<br/>- app\_scope\_ids: Graph appScopeIds used as given, for a scope or data source the inputs above do<br/>  not cover.<br/>- display\_name: the name in the portal. Default the label; an entry with several roles adds the<br/>  role to each name.<br/>- constrain\_privileged: null applies the privileged guard when the role is privileged (see<br/>  privileged\_permissions), true always applies it, false never does. The guard fails the plan when<br/>  a guarded assignment covers all\_data\_sources or has a principal that is not a group. | <pre>map(object({<br/>    principal_ids        = optional(list(string), [])<br/>    role_names           = optional(list(string), [])<br/>    role_ids             = optional(list(string), [])<br/>    role_definition_keys = optional(list(string), [])<br/>    data_sources         = optional(list(string), [])<br/>    all_data_sources     = optional(bool, false)<br/>    scope_names          = optional(list(string), [])<br/>    app_scope_ids        = optional(list(string), [])<br/>    display_name         = optional(string)<br/>    constrain_privileged = optional(bool)<br/>  }))</pre> | `{}` | no |
| <a name="input_role_definitions"></a> [role\_definitions](#input\_role\_definitions) | Unified RBAC custom roles to create, keyed by display name. Assignments in the same call use a<br/>role through role\_definition\_keys.<br/><br/>- permissions: the action strings the role grants, such as<br/>  microsoft.xdr/secops/securitydata/alerts/manage. A `*` stands for any part of the path, and<br/>  takes in permissions Microsoft adds later.<br/>- description: free text shown in the portal. | <pre>map(object({<br/>    permissions = list(string)<br/>    description = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for each call's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults. | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_guarded_assignments"></a> [guarded\_assignments](#output\_guarded\_assignments) | The keys of assignments the privileged guard applied to. |
| <a name="output_principal_ids"></a> [principal\_ids](#output\_principal\_ids) | The distinct principal ids that received an assignment. |
| <a name="output_role_assignment_ids"></a> [role\_assignment\_ids](#output\_role\_assignment\_ids) | Map of assignment key ("label\|rN") to the id Graph gave the assignment. |
| <a name="output_role_assignment_ids_zipmap"></a> [role\_assignment\_ids\_zipmap](#output\_role\_assignment\_ids\_zipmap) | Map of assignment key to an object of its display name and id, for easy composition. |
| <a name="output_role_assignments"></a> [role\_assignments](#output\_role\_assignments) | Map of assignment key to its id, display name, role, principals and appScopeIds. |
| <a name="output_role_definition_ids"></a> [role\_definition\_ids](#output\_role\_definition\_ids) | Map of custom role name to its role definition id (feed this to role\_ids in other calls). |
| <a name="output_role_definition_ids_zipmap"></a> [role\_definition\_ids\_zipmap](#output\_role\_definition\_ids\_zipmap) | Map of custom role name to an object of its name and id, for easy composition. |
| <a name="output_role_definitions"></a> [role\_definitions](#output\_role\_definitions) | Map of custom role name to its id, description, permissions and whether it is privileged. |
| <a name="output_scopes"></a> [scopes](#output\_scopes) | The distinct appScopeIds the assignments cover. |
<!-- END_TF_DOCS -->
