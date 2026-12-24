policytest {
  targets = ["msgraph_xdr_urbac_role_assignment.policy.hcl"]
}

locals {
  roles       = "roleManagement/defender/roleDefinitions"
  assignments = "roleManagement/defender/roleAssignments"
}

# What the module builds for a role with one permission.
resource "msgraph_resource" "role_with_named_permissions" {
  attrs = {
    url = local.roles
    body = {
      displayName     = "Defender Settings Admin"
      description     = ""
      rolePermissions = [{ allowedResourceActions = ["microsoft.xdr/configuration/security/core/manage"] }]
    }
  }
}

resource "msgraph_resource" "role_with_a_wildcard" {
  expect_failure = true
  attrs = {
    url = local.roles
    body = {
      displayName = "Example"
      description = ""
      rolePermissions = [{
        allowedResourceActions = [
          "microsoft.xdr/secops/securitydata/basics/read",
          "microsoft.xdr/configuration/*/manage",
        ]
      }]
    }
  }
}

resource "msgraph_resource" "wildcard_in_a_second_grant" {
  expect_failure = true
  attrs = {
    url = local.roles
    body = {
      displayName = "Example"
      rolePermissions = [
        { allowedResourceActions = ["microsoft.xdr/secops/securitydata/basics/read"] },
        { allowedResourceActions = ["microsoft.xdr/secops/*/manage"] },
      ]
    }
  }
}

resource "msgraph_resource" "role_without_permissions" {
  expect_failure = true
  attrs = {
    url  = local.roles
    body = { displayName = "Example" }
  }
}

resource "msgraph_resource" "grant_without_actions" {
  expect_failure = true
  attrs = {
    url  = local.roles
    body = { displayName = "Example", rolePermissions = [{}] }
  }
}

resource "msgraph_resource" "actions_null" {
  expect_failure = true
  attrs = {
    url  = local.roles
    body = { displayName = "Example", rolePermissions = [{ allowedResourceActions = null }] }
  }
}

resource "msgraph_resource" "empty_role" {
  expect_failure = true
  attrs = {
    url  = local.roles
    body = { displayName = "Example", rolePermissions = [] }
  }
}

# What the module builds for an assignment over two services.
resource "msgraph_resource" "assignment_over_named_services" {
  attrs = {
    url = local.assignments
    body = {
      displayName      = "soc"
      roleDefinitionId = "00000000-0000-0000-0000-000000000000"
      principalIds     = ["11111111-1111-1111-1111-111111111111"]
      appScopeIds      = ["Mde", "Mdi"]
    }
  }
}

# A scope made in the portal starts with a slash too, and is fine.
resource "msgraph_resource" "assignment_over_a_scope" {
  attrs = {
    url = local.assignments
    body = {
      displayName      = "example"
      roleDefinitionId = "00000000-0000-0000-0000-000000000000"
      principalIds     = ["11111111-1111-1111-1111-111111111111"]
      appScopeIds      = ["/CloudSet/123"]
    }
  }
}

resource "msgraph_resource" "assignment_over_every_service" {
  expect_failure = true
  attrs = {
    url = local.assignments
    body = {
      displayName      = "example"
      roleDefinitionId = "00000000-0000-0000-0000-000000000000"
      principalIds     = ["11111111-1111-1111-1111-111111111111"]
      appScopeIds      = ["/"]
    }
  }
}

resource "msgraph_resource" "every_service_beside_a_named_one" {
  expect_failure = true
  attrs = {
    url = local.assignments
    body = {
      displayName      = "example"
      roleDefinitionId = "00000000-0000-0000-0000-000000000000"
      principalIds     = ["11111111-1111-1111-1111-111111111111"]
      appScopeIds      = ["Mde", "/"]
    }
  }
}

resource "msgraph_resource" "assignment_without_app_scopes" {
  expect_failure = true
  attrs = {
    url = local.assignments
    body = {
      displayName       = "example"
      roleDefinitionId  = "00000000-0000-0000-0000-000000000000"
      principalIds      = ["11111111-1111-1111-1111-111111111111"]
      directoryScopeIds = ["/"]
    }
  }
}

resource "msgraph_resource" "app_scopes_null" {
  expect_failure = true
  attrs = {
    url = local.assignments
    body = {
      displayName      = "example"
      roleDefinitionId = "00000000-0000-0000-0000-000000000000"
      principalIds     = ["11111111-1111-1111-1111-111111111111"]
      appScopeIds      = null
    }
  }
}

# Roles and assignments of other services, such as Intune, are left alone.
resource "msgraph_resource" "intune_role" {
  attrs = {
    url  = "roleManagement/deviceManagement/roleDefinitions"
    body = { displayName = "Example", rolePermissions = [{ allowedResourceActions = ["Microsoft.Intune/*"] }] }
  }
}

resource "msgraph_resource" "intune_assignment" {
  attrs = {
    url  = "roleManagement/deviceManagement/roleAssignments"
    body = { displayName = "example", appScopeIds = ["/"] }
  }
}
