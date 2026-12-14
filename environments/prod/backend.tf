terraform {
  # Backend is intentionally partial: values are supplied at init time via
  # -backend-config (see backend.tfbackend.example) so that no subscription or
  # storage account identifiers are hardcoded in the repository.
  # The state key for this root is prod.tfstate.
  backend "azurerm" {}
}
