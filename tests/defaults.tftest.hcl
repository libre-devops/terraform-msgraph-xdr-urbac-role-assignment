# Plan-time tests with a mocked msgraph provider: no cloud, no credentials. The principal lookup is
# overridden with the types Graph would return, so the tests pin what the module sends, how it
# expands entries, and what the guard and the validations refuse.

mock_provider "msgraph" {}

# 1111... is a group, 2222... a user, 3333... a service principal. 4444... is not in the directory.
override_data {
  target = data.msgraph_resource_action.principals
  values = {
    output = {
      objects = [
        { id = "11111111-1111-1111-1111-111111111111", type = "#microsoft.graph.group" },
        { id = "22222222-2222-2222-2222-222222222222", type = "#microsoft.graph.user" },
        { id = "33333333-3333-3333-3333-333333333333", type = "#microsoft.graph.servicePrincipal" },
      ]
    }
  }
}

override_data {
  target = data.msgraph_resource.role_by_name
  values = {
    output = {
      found       = 1
      id          = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      permissions = ["microsoft.xdr/securityposture/posturemanagement/vulnerabilitymanagement/read"]
    }
  }
}

override_data {
  target = data.msgraph_resource.role_by_id
  values = {
    output = {
      permissions = ["microsoft.xdr/configuration/security/manage"]
    }
  }
}

override_data {
  target = data.msgraph_resource.custom_app_scopes
  values = {
    output = {
      scopes = [
        { id = "00567", type = "DeviceGroups", name = "Tier 0 servers" },
        { id = "00123", type = "UserGroupIds", name = "Shared" },
        { id = "00124", type = "DeviceGroups", name = "Shared" },
      ]
    }
  }
}

variables {
  role_definitions = {
    "SOC Analyst" = {
      description = "Triage alerts and run basic response"
      permissions = [
        "microsoft.xdr/secops/securitydata/alerts/manage",
        "microsoft.xdr/secops/rawdata/huntingschema/read",
      ]
    }
    "Defender Settings Admin" = {
      permissions = ["microsoft.xdr/configuration/security/manage"]
    }
  }
}

run "nothing_without_inputs" {
  command = plan

  variables {
    role_definitions = {}
    role_assignments = {}
  }

  assert {
    condition     = length(msgraph_resource.role_definition) + length(msgraph_resource.role_assignment) == 0
    error_message = "With no inputs, nothing should be created."
  }

  assert {
    condition     = length(data.msgraph_resource_action.principals) + length(data.msgraph_resource.custom_app_scopes) == 0
    error_message = "With no assignments, nothing should be looked up."
  }
}

run "defines_and_assigns" {
  # Applied against the mock, so role ids exist and the assignment can be checked against them.
  command = apply

  variables {
    role_assignments = {
      soc = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["Mdi", "Mde"]
      }
    }
  }

  assert {
    condition     = msgraph_resource.role_definition["SOC Analyst"].url == "roleManagement/defender/roleDefinitions" && msgraph_resource.role_definition["SOC Analyst"].api_version == "beta"
    error_message = "Roles should be created in the Defender provider's collection, through Graph beta."
  }

  assert {
    condition     = msgraph_resource.role_definition["SOC Analyst"].body.displayName == "SOC Analyst" && msgraph_resource.role_definition["SOC Analyst"].body.description == "Triage alerts and run basic response"
    error_message = "A role should be named by its key, with its description."
  }

  assert {
    condition     = msgraph_resource.role_definition["SOC Analyst"].body.rolePermissions[0].allowedResourceActions == tolist(["microsoft.xdr/secops/rawdata/huntingschema/read", "microsoft.xdr/secops/securitydata/alerts/manage"])
    error_message = "A role's permissions should be sent sorted, as allowedResourceActions."
  }

  assert {
    condition     = msgraph_resource.role_definition["Defender Settings Admin"].body.description == ""
    error_message = "A description not given should be sent empty, which clears an old one."
  }

  assert {
    condition     = msgraph_resource.role_assignment["soc|r0"].url == "roleManagement/defender/roleAssignments"
    error_message = "Assignments should be created in the Defender provider's collection."
  }

  assert {
    condition     = msgraph_resource.role_assignment["soc|r0"].body.roleDefinitionId == msgraph_resource.role_definition["SOC Analyst"].id
    error_message = "role_definition_keys should resolve to the id of the role this call creates."
  }

  assert {
    condition     = sort(keys(msgraph_resource.role_assignment["soc|r0"].body)) == tolist(["appScopeIds", "displayName", "principalIds", "roleDefinitionId"])
    error_message = "An assignment should carry these four and no @odata.type or description, which Graph refuses."
  }

  assert {
    condition     = msgraph_resource.role_assignment["soc|r0"].body.displayName == "soc" && msgraph_resource.role_assignment["soc|r0"].body.appScopeIds == tolist(["Mde", "Mdi"])
    error_message = "A one-role entry should be named by its label, with its data sources sorted."
  }

  assert {
    condition     = msgraph_resource.role_assignment["soc|r0"].body.principalIds == tolist(["11111111-1111-1111-1111-111111111111"])
    error_message = "The principals given should be sent."
  }

  assert {
    condition     = length(output.guarded_assignments) == 0 && output.role_definitions["Defender Settings Admin"].privileged && !output.role_definitions["SOC Analyst"].privileged
    error_message = "Only the settings role should be privileged, and the SOC assignment should not be guarded."
  }
}

run "expands_by_role" {
  command = plan

  variables {
    role_assignments = {
      tier1 = {
        role_names           = ["Posture Reader"]
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"]
        data_sources         = ["Mde"]
        display_name         = "Tier 1"
      }
    }
  }

  assert {
    condition     = length(msgraph_resource.role_assignment) == 2
    error_message = "An entry should become one assignment per role, with every principal in each."
  }

  assert {
    condition     = msgraph_resource.role_assignment["tier1|r0"].body.displayName == "Tier 1 (Posture Reader)" && msgraph_resource.role_assignment["tier1|r1"].body.displayName == "Tier 1 (SOC Analyst)"
    error_message = "A several-role entry should add the role to each assignment's name."
  }

  assert {
    condition     = msgraph_resource.role_assignment["tier1|r0"].body.roleDefinitionId == "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
    error_message = "role_names should resolve to the id Graph returns for the name."
  }

  assert {
    condition     = length(msgraph_resource.role_assignment["tier1|r0"].body.principalIds) == 2
    error_message = "Both principals should be in each assignment."
  }
}

run "guard_refuses_privileged_to_user" {
  command = plan

  variables {
    role_assignments = {
      admins = {
        role_definition_keys = ["Defender Settings Admin"]
        principal_ids        = ["22222222-2222-2222-2222-222222222222"]
        data_sources         = ["Mde"]
      }
    }
  }

  expect_failures = [msgraph_resource.role_assignment]
}

run "guard_refuses_privileged_over_all_data_sources" {
  command = plan

  variables {
    role_assignments = {
      admins = {
        role_definition_keys = ["Defender Settings Admin"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        all_data_sources     = true
      }
    }
  }

  expect_failures = [msgraph_resource.role_assignment]
}

run "guard_allows_privileged_to_group" {
  command = plan

  variables {
    role_assignments = {
      admins = {
        role_definition_keys = ["Defender Settings Admin"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["Mde", "Mdi"]
      }
    }
  }

  assert {
    condition     = output.guarded_assignments == ["admins|r0"]
    error_message = "A privileged role to a group should be guarded and allowed."
  }
}

run "guard_opts_out" {
  command = plan

  variables {
    role_assignments = {
      breakglass = {
        role_definition_keys = ["Defender Settings Admin"]
        principal_ids        = ["22222222-2222-2222-2222-222222222222"]
        all_data_sources     = true
        constrain_privileged = false
      }
    }
  }

  assert {
    condition     = length(output.guarded_assignments) == 0 && msgraph_resource.role_assignment["breakglass|r0"].body.appScopeIds == tolist(["/"])
    error_message = "constrain_privileged = false should lift the guard, and all_data_sources should send \"/\"."
  }
}

run "guard_sees_wildcards" {
  command = plan

  variables {
    privileged_permissions = ["microsoft.xdr/configuration/security/manage"]
    role_definitions = {
      "Everything" = { permissions = ["microsoft.xdr/configuration/*/manage"] }
    }
    role_assignments = {
      everything = {
        role_definition_keys = ["Everything"]
        principal_ids        = ["22222222-2222-2222-2222-222222222222"]
        data_sources         = ["Mde"]
      }
    }
  }

  expect_failures = [msgraph_resource.role_assignment, check.custom_roles_avoid_wildcards]
}

run "guard_reads_roles_given_by_id" {
  command = plan

  variables {
    role_assignments = {
      existing = {
        role_ids      = ["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
        principal_ids = ["22222222-2222-2222-2222-222222222222"]
        data_sources  = ["Mde"]
      }
    }
  }

  # The role read for that id holds a privileged permission, so the user is refused.
  expect_failures = [msgraph_resource.role_assignment]
}

run "refuses_missing_principals" {
  command = plan

  variables {
    role_assignments = {
      soc = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["44444444-4444-4444-4444-444444444444"]
        data_sources         = ["Mde"]
      }
    }
  }

  expect_failures = [msgraph_resource.role_assignment]
}

run "refuses_service_principals" {
  command = plan

  variables {
    role_assignments = {
      soc = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["33333333-3333-3333-3333-333333333333"]
        data_sources         = ["Mde"]
      }
    }
  }

  expect_failures = [msgraph_resource.role_assignment]
}

run "skips_lookup_when_asked" {
  command = plan

  variables {
    check_principals = false
    role_assignments = {
      admins = {
        role_definition_keys = ["Defender Settings Admin"]
        principal_ids        = ["44444444-4444-4444-4444-444444444444"]
        data_sources         = ["Mde"]
      }
    }
  }

  assert {
    condition     = length(data.msgraph_resource_action.principals) == 0
    error_message = "check_principals = false should skip the lookup."
  }

  expect_failures = [check.guard_sees_principal_types]
}

run "resolves_scope_names" {
  command = plan

  variables {
    role_assignments = {
      servers = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["Mde"]
        scope_names          = ["Tier 0 servers"]
      }
    }
  }

  assert {
    condition     = msgraph_resource.role_assignment["servers|r0"].body.appScopeIds == tolist(["/DeviceGroups/00567", "Mde"])
    error_message = "A scope name should resolve to /<type>/<id>, alongside the data sources."
  }
}

run "refuses_ambiguous_scope_names" {
  command = plan

  variables {
    role_assignments = {
      shared = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        scope_names          = ["Shared"]
      }
    }
  }

  expect_failures = [data.msgraph_resource.custom_app_scopes]
}

run "refuses_unknown_role_names" {
  command = plan

  override_data {
    target = data.msgraph_resource.role_by_name
    values = {
      output = { found = 0, id = null, permissions = null }
    }
  }

  variables {
    role_assignments = {
      soc = {
        role_names    = ["No Such Role"]
        principal_ids = ["11111111-1111-1111-1111-111111111111"]
        data_sources  = ["Mde"]
      }
    }
  }

  expect_failures = [data.msgraph_resource.role_by_name]
}

run "validates_where_an_assignment_applies" {
  command = plan

  variables {
    role_assignments = {
      nowhere = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
      }
    }
  }

  expect_failures = [var.role_assignments]
}

run "validates_all_data_sources_alone" {
  command = plan

  variables {
    role_assignments = {
      both = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["Mde"]
        all_data_sources     = true
      }
    }
  }

  expect_failures = [var.role_assignments]
}

run "validates_data_sources" {
  command = plan

  variables {
    role_assignments = {
      typo = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["MDE"]
      }
    }
  }

  expect_failures = [var.role_assignments]
}

run "validates_slash_in_app_scope_ids" {
  command = plan

  variables {
    role_assignments = {
      hidden = {
        role_definition_keys = ["SOC Analyst"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        app_scope_ids        = ["/"]
      }
    }
  }

  expect_failures = [var.role_assignments]
}

run "validates_role_definition_keys" {
  command = plan

  variables {
    role_assignments = {
      missing = {
        role_definition_keys = ["Not Defined"]
        principal_ids        = ["11111111-1111-1111-1111-111111111111"]
        data_sources         = ["Mde"]
      }
    }
  }

  expect_failures = [var.role_assignments]
}

run "validates_permission_strings" {
  command = plan

  variables {
    role_definitions = {
      "Bad" = { permissions = ["Microsoft.XDR/SecOps/read"] }
    }
  }

  expect_failures = [var.role_definitions]
}

run "refuses_permissions_graph_refuses" {
  command = plan

  variables {
    role_definitions = {
      "Posture" = { permissions = ["microsoft.xdr/securityposture/read"] }
    }
  }

  expect_failures = [var.role_definitions]
}

run "warns_on_unknown_permissions" {
  command = plan

  variables {
    role_definitions = {
      "Typo" = { permissions = ["microsoft.xdr/secops/securitydata/alert/manage"] }
    }
  }

  expect_failures = [check.custom_roles_use_known_permissions]
}

run "takes_permissions_the_caller_has_confirmed" {
  command = plan

  variables {
    role_definitions = {
      "Newer" = { permissions = ["microsoft.xdr/secops/securitydata/newer/manage"] }
    }
    additional_known_permissions = ["microsoft.xdr/secops/securitydata/newer/manage"]
  }

  assert {
    condition     = length(local.unknown_permissions["Newer"]) == 0
    error_message = "A permission the caller has confirmed should draw no warning."
  }
}

run "still_refuses_what_graph_refuses" {
  command = plan

  variables {
    role_definitions = {
      "Posture" = { permissions = ["microsoft.xdr/securityposture/read"] }
    }
    additional_known_permissions = ["microsoft.xdr/securityposture/read"]
  }

  expect_failures = [var.role_definitions]
}

run "sends_the_names_graph_stores" {
  command = plan

  variables {
    role_definitions = {
      "Settings" = {
        permissions = ["microsoft.xdr/configuration/security/manage", "microsoft.xdr/configuration/security/core/manage", "microsoft.xdr/secops/securitydata/read"]
      }
    }
  }

  assert {
    condition     = msgraph_resource.role_definition["Settings"].body.rolePermissions[0].allowedResourceActions == tolist(["microsoft.xdr/configuration/security/core/manage", "microsoft.xdr/secops/securitydata/basics/read"])
    error_message = "A renamed permission should be sent under the name Graph stores, and only once."
  }

  assert {
    condition     = output.role_definitions["Settings"].privileged
    error_message = "A renamed permission should still count as privileged."
  }
}

run "warns_on_permissions_graph_drops" {
  command = plan

  variables {
    role_definitions = {
      "Applications" = { permissions = ["microsoft.xdr/securityposture/posturemanagement/applicationhandling/manage"] }
    }
  }

  expect_failures = [check.custom_roles_keep_their_permissions]
}

# The schema and the module keep the same facts, so a YAML file that passes one passes the other.
run "schema_agrees_with_the_module" {
  command = plan

  variables {
    role_definitions = {}
    role_assignments = {}
  }

  assert {
    condition     = toset(jsondecode(file("schema/urbac.schema.json"))["$defs"].permission.enum) == toset(local.known_permissions)
    error_message = "The permission list in schema/urbac.schema.json and known_permissions in permissions.tf must match."
  }

  assert {
    condition     = length(distinct(concat(local.known_permissions, keys(local.renamed_permissions), local.dropped_permissions, local.refused_permissions))) == 55
    error_message = "Each of the 55 permissions tried belongs in exactly one list."
  }
}

# The provider looks for an expression in every answer, so one that fits an answer that worked would
# send a create again.
run "a_retry_expression_only_fits_an_answer_that_failed" {
  command = plan

  variables {
    retry_error_message_regex = ["principal", "(?i)DOES NOT EXIST", "RESPONSE 403"]
  }

  assert {
    condition = alltrue([
      for expression in local.retry.error_message_regex :
      length(regexall(expression, "POST https://graph.microsoft.com/beta/roleManagement/defender/roleAssignments\nRESPONSE 201: 201 Created\nERROR CODE UNAVAILABLE\n{ \"displayName\": \"does not exist\", \"principalIds\": [] }")) == 0
    ])
    error_message = "No expression may fit an answer that worked, whatever words it holds."
  }

  assert {
    condition = alltrue([
      for i, answer in ["RESPONSE 400: 400 Bad Request\nERROR CODE: BadRequest\n{ \"message\": \"Unknown principal\" }", "RESPONSE 400: 400 Bad Request\nERROR CODE: BadRequest\n{ \"message\": \"It does not exist\" }", "RESPONSE 403: 403 Forbidden\nERROR CODE: Forbidden"] :
      length(regexall(local.retry.error_message_regex[i], "POST https://graph.microsoft.com/beta/roleManagement/defender/roleAssignments\n${answer}")) == 1
    ])
    error_message = "Each expression should fit the error it was written for."
  }

  assert {
    condition = alltrue(concat(
      [for r in msgraph_resource.role_definition : r.retry.error_message_regex == tolist(local.retry.error_message_regex)],
      [for r in msgraph_resource.role_assignment : r.retry.error_message_regex == tolist(local.retry.error_message_regex)],
    ))
    error_message = "The roles and the assignments should both take the guarded expressions."
  }
}

# The provider refuses an empty list, in an error that does not name the input.
run "no_retry_expressions_means_none" {
  command = plan

  variables {
    retry_error_message_regex = []
  }

  assert {
    condition     = alltrue([for r in msgraph_resource.role_assignment : r.retry == null])
    error_message = "An empty list should count as one that was not given."
  }
}
