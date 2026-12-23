# The YAML the examples recommend, planned with mocked providers: decoded, passed straight into the
# module, and accepted by its validations and its guard. No cloud, no credentials.

mock_provider "msgraph" {}
mock_provider "azuread" {
  mock_data "azuread_client_config" {
    defaults = {
      object_id = "99999999-9999-9999-9999-999999999999"
    }
  }
}

run "minimal_example" {
  command = plan

  module {
    source = "./examples/minimal"
  }

  assert {
    condition     = keys(output.role_definition_ids) == ["LDO Posture Reader"]
    error_message = "The minimal example should create the one role its file defines."
  }

  assert {
    condition     = output.role_assignments["posture_readers|r0"].app_scope_ids == tolist(["Mdc"])
    error_message = "The minimal example should assign its role over Defender for Cloud."
  }
}

run "complete_example" {
  command = plan

  module {
    source = "./examples/complete"
  }

  assert {
    condition     = keys(output.role_definitions) == ["LDO Cloud Posture Reader", "LDO Defender Settings Admin", "LDO SOC Tier 1", "LDO SOC Tier 2", "LDO Security Reader"]
    error_message = "Every file's role should reach the module."
  }

  assert {
    condition     = output.role_definitions["LDO SOC Tier 1"].permissions == sort(yamldecode(file("examples/complete/urbac/soc-tier1.yaml")).role_definitions["LDO SOC Tier 1"].permissions)
    error_message = "A role's permissions should reach the module as the file has them."
  }

  assert {
    condition     = output.guarded_assignments == ["defender_admins|r0"]
    error_message = "Only the settings admin assignment should be guarded."
  }

  assert {
    condition     = output.role_assignments["security_managers|r0"].app_scope_ids == tolist(["/"])
    error_message = "all_data_sources should reach the assignment as the / scope."
  }

  assert {
    condition     = output.role_assignments["cloud_posture|r0"].app_scope_ids == tolist(["Mdc"])
    error_message = "app_scope_ids should reach the assignment as written."
  }
}

# Straight from yamldecode, with every key the schema allows but the groups, which an example turns
# into principal ids.
run "every_key" {
  command = plan

  variables {
    check_principals = false
    role_definitions = yamldecode(file("tests/fixtures/valid/every-key.yaml")).role_definitions
    role_assignments = yamldecode(file("tests/fixtures/valid/every-key.yaml")).role_assignments
  }

  override_data {
    target = data.msgraph_resource.role_by_name
    values = { output = { found = 1, id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", permissions = [] } }
  }

  override_data {
    target = data.msgraph_resource.role_by_id
    values = { output = { permissions = [] } }
  }

  override_data {
    target = data.msgraph_resource.custom_app_scopes
    values = { output = { scopes = [{ id = "00567", type = "DeviceGroups", name = "Tier 0 servers" }] } }
  }

  assert {
    condition     = output.role_assignments["by_key|r0"].app_scope_ids == tolist(["/DeviceGroups/00567", "Mda", "Mdc", "Mde", "Mdi", "Mdo", "SecureScoreExternal"])
    error_message = "Every data source the schema allows, and a scope by name, should reach the assignment."
  }

  assert {
    condition     = output.role_assignments["by_key|r0"].display_name == "SOC over everything named" && output.role_assignments["by_name|r0"].app_scope_ids == tolist(["/DeviceGroups/00567"])
    error_message = "display_name and app_scope_ids should pass through."
  }

  assert {
    condition     = output.role_assignments["by_id|r0"].app_scope_ids == tolist(["/"])
    error_message = "all_data_sources should become the / scope."
  }

  # An entry whose only principals are groups has none here: the example looks their ids up.
  expect_failures = [check.entries_have_principals]
}
