# This module's limits on Defender XDR Unified RBAC: no wildcards in a custom role, and no assignment over every
# service. In an HCP Terraform or Terraform Enterprise policy set they check every role and assignment a plan
# writes to roleManagement/defender with msgraph_resource, whichever module or resource block it comes from.
policy {
  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource_policy "msgraph_resource" "defender_role_names_its_permissions" {
  enforcement_level = "advisory"

  # Graph takes the address in any case, with a slash in front or not.
  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "rolemanagement/defender/roledefinitions")

  locals {
    # A role whose permissions cannot be read counts as a wildcard, so that it fails.
    permissions = core::try(core::flatten([
      for grant in attrs.body.rolePermissions : [for action in grant.allowedResourceActions : action]
    ]), ["*"])
  }

  enforce {
    condition     = core::length(local.permissions) > 0 ? core::anytrue([for permission in local.permissions : core::contains_substring(permission, "*")]) == false : false
    error_message = "Name each permission in allowedResourceActions instead of using a wildcard, because a wildcard also grants the permissions Microsoft adds under it later."
  }
}

resource_policy "msgraph_resource" "defender_assignment_names_its_services" {
  enforcement_level = "advisory"

  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "rolemanagement/defender/roleassignments")

  locals {
    # Missing or null leaves an empty list, which fails too.
    scopes = core::try([for scope in attrs.body.appScopeIds : scope], [])
  }

  enforce {
    condition     = core::length(local.scopes) > 0 ? core::anytrue([for scope in local.scopes : scope == "/"]) == false : false
    error_message = "Name each service in appScopeIds, such as Mde or Mdi, instead of a slash (all_data_sources in the Libre DevOps module), because a slash also covers services Microsoft adds later. Ignore this for a role that only reads and is meant to see everything, or for an emergency access group."
  }
}
