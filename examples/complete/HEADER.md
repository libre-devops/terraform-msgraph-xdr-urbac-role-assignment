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
