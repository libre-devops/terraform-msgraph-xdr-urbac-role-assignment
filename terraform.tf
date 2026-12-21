terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    msgraph = {
      source = "Microsoft/msgraph"
      # 0.5.0 sends a whole nested object when part of it changes, which rolePermissions needs, and
      # 0.6.0 is the floor the other libre-devops msgraph modules use. CI validates and tests on it.
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}
