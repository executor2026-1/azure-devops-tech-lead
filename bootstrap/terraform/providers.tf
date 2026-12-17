provider "azurerm" {
  subscription_id = var.subscription_id
  tenant_id       = var.tenant_id

  # State containers and blobs are created over the data plane. Shared keys are
  # disabled on the state account, so the provider must authenticate with Entra.
  storage_use_azuread = true

  features {}
}

provider "azuread" {
  tenant_id = var.tenant_id
}
