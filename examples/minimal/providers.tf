# Both providers sign in from the environment: the ARM_* and OIDC variables in CI, or a service
# principal the Azure CLI is signed in as. A user signed in to the Azure CLI cannot get the Defender
# role permissions from Graph, so run this as a service principal.
provider "azuread" {}

provider "msgraph" {}
