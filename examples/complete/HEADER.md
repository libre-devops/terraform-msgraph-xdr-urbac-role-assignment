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
