# Graph publishes no list of Unified RBAC permissions, so these are kept here to catch a wrong string
# at plan. Each was sent to Graph in a role definition on 22 December 2026.
locals {
  # Graph accepted these. A permission that is not here may still be valid: it draws a warning.
  known_permissions = [
    "microsoft.xdr/configuration/*/manage",
    "microsoft.xdr/configuration/*/read",
    "microsoft.xdr/configuration/authorization/manage",
    "microsoft.xdr/configuration/authorization/read",
    "microsoft.xdr/configuration/security/*/manage",
    "microsoft.xdr/configuration/security/*/read",
    "microsoft.xdr/configuration/security/core/manage",
    "microsoft.xdr/configuration/security/core/read",
    "microsoft.xdr/configuration/security/detectiontuning/manage",
    "microsoft.xdr/configuration/security/manage",
    "microsoft.xdr/configuration/security/read",
    "microsoft.xdr/configuration/system/manage",
    "microsoft.xdr/configuration/system/read",
    "microsoft.xdr/dataops/*/manage",
    "microsoft.xdr/dataops/*/read",
    "microsoft.xdr/dataops/datamanagement/data/manage",
    "microsoft.xdr/secops/*/manage",
    "microsoft.xdr/secops/*/read",
    "microsoft.xdr/secops/rawdata/emailcontent/read",
    "microsoft.xdr/secops/rawdata/emailwithalertcontent/read",
    "microsoft.xdr/secops/rawdata/huntingschema/read",
    "microsoft.xdr/secops/rawdata/quarantineemailcontent/read",
    "microsoft.xdr/secops/securitydata/*/read",
    "microsoft.xdr/secops/securitydata/alerts/manage",
    "microsoft.xdr/secops/securitydata/automation/actions-hard/manage",
    "microsoft.xdr/secops/securitydata/automation/approve-hard/manage",
    "microsoft.xdr/secops/securitydata/automation/integrations/read",
    "microsoft.xdr/secops/securitydata/automation/playbooks/read",
    "microsoft.xdr/secops/securitydata/automation/rules/read",
    "microsoft.xdr/secops/securitydata/basics/read",
    "microsoft.xdr/secops/securitydata/contenthub/read",
    "microsoft.xdr/secops/securitydata/copilot/read",
    "microsoft.xdr/secops/securitydata/emailadvancedactions/manage",
    "microsoft.xdr/secops/securitydata/emailquarantine/manage",
    "microsoft.xdr/secops/securitydata/filecollection/manage",
    "microsoft.xdr/secops/securitydata/liveresponse-advanced/manage",
    "microsoft.xdr/secops/securitydata/liveresponse-basic/manage",
    "microsoft.xdr/secops/securitydata/read",
    "microsoft.xdr/secops/securitydata/response/manage",
    "microsoft.xdr/secops/securitydata/workbooks/read",
    "microsoft.xdr/securityposture/*/manage",
    "microsoft.xdr/securityposture/*/read",
    "microsoft.xdr/securityposture/posturemanagement/*/manage",
    "microsoft.xdr/securityposture/posturemanagement/*/read",
    "microsoft.xdr/securityposture/posturemanagement/applicationhandling/manage",
    "microsoft.xdr/securityposture/posturemanagement/baselineassessmentprofiles/manage",
    "microsoft.xdr/securityposture/posturemanagement/exceptionhandling/manage",
    "microsoft.xdr/securityposture/posturemanagement/remediate/manage",
    "microsoft.xdr/securityposture/posturemanagement/securescore/manage",
    "microsoft.xdr/securityposture/posturemanagement/vulnerabilitymanagement/read",
  ]

  # Graph refused these as not a valid permission, although some appear in its own examples.
  refused_permissions = [
    "microsoft.xdr/*",
    "microsoft.xdr/securityposture/*",
    "microsoft.xdr/securityposture/posturemanagement/read",
    "microsoft.xdr/securityposture/posturemanagement/remediationhandling/manage",
    "microsoft.xdr/securityposture/read",
  ]

  unknown_permissions = {
    for name, d in var.role_definitions : name => [
      for p in d.permissions : p if !contains(local.known_permissions, p) && !contains(local.refused_permissions, p)
    ]
  }
}
