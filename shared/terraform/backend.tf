terraform {
  required_version = ">= 1.9.0"

  # Backend is intentionally partial: values are supplied at init time via
  # -backend-config (see backend.tfbackend.example). The state key for this
  # root is shared.tfstate.
  backend "azurerm" {}
}
