variable "admin_user_ids" {
  description = "Object ids of the users to make eligible for the admin group, with its PIM policy. Empty skips PIM for Groups, which needs the PrivilegedEligibilitySchedule and RoleManagementPolicy permissions for groups."
  type        = list(string)
  default     = []
}

variable "data_sources" {
  description = "The Defender services the roles apply to. Each must use Unified RBAC in the tenant."
  type        = list(string)
  default     = ["Mde", "Mdi", "Mdo", "Mda"]
}

variable "short" {
  description = "Short product code used in names."
  type        = string
  default     = "ldo"
}
