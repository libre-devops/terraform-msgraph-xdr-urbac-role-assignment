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
