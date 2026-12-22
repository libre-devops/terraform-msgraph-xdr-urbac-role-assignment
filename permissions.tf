# Graph publishes no list of Unified RBAC permissions, so these are kept here to catch a wrong string
# at plan. On 22 December 2026 each was sent to Graph in a role of its own, and the role read back.
locals {
  # Stored as sent. A permission that is in none of these lists may still be valid: it draws a warning.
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
    "microsoft.xdr/secops/securitydata/response/manage",
    "microsoft.xdr/secops/securitydata/workbooks/read",
    "microsoft.xdr/securityposture/*/manage",
    "microsoft.xdr/securityposture/*/read",
    "microsoft.xdr/securityposture/posturemanagement/*/manage",
    "microsoft.xdr/securityposture/posturemanagement/*/read",
    "microsoft.xdr/securityposture/posturemanagement/exceptionhandling/manage",
    "microsoft.xdr/securityposture/posturemanagement/remediate/manage",
    "microsoft.xdr/securityposture/posturemanagement/securescore/manage",
    "microsoft.xdr/securityposture/posturemanagement/vulnerabilitymanagement/read",
  ]

  # Accepted, but stored under another name. The module sends the stored name, or every later plan
  # would show a change.
  renamed_permissions = {
    "microsoft.xdr/configuration/security/manage" = "microsoft.xdr/configuration/security/core/manage"
    "microsoft.xdr/configuration/security/read"   = "microsoft.xdr/configuration/security/core/read"
    "microsoft.xdr/secops/securitydata/read"      = "microsoft.xdr/secops/securitydata/basics/read"
  }

  # Accepted, but gone when the role is read back.
  dropped_permissions = [
    "microsoft.xdr/securityposture/posturemanagement/applicationhandling/manage",
    "microsoft.xdr/securityposture/posturemanagement/baselineassessmentprofiles/manage",
  ]

  # Refused as not a valid permission, although some appear in Graph's own examples.
  refused_permissions = [
    "microsoft.xdr/*",
    "microsoft.xdr/securityposture/*",
    "microsoft.xdr/securityposture/posturemanagement/read",
    "microsoft.xdr/securityposture/posturemanagement/remediationhandling/manage",
    "microsoft.xdr/securityposture/read",
  ]

  # What each role is sent with, and what the privileged guard reads.
  sent_permissions = {
    for name, d in var.role_definitions : name => sort(distinct([for p in d.permissions : lookup(local.renamed_permissions, p, p)]))
  }
  privileged_permissions = distinct([for p in var.privileged_permissions : lookup(local.renamed_permissions, p, p)])

  lost_permissions = {
    for name, ps in local.sent_permissions : name => [for p in ps : p if contains(local.dropped_permissions, p)]
  }
  unknown_permissions = {
    for name, ps in local.sent_permissions : name => [
      for p in ps : p if !contains(concat(local.known_permissions, var.additional_known_permissions, local.dropped_permissions, local.refused_permissions), p)
    ]
  }
}
