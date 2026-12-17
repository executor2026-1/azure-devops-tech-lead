terraform {
  # Partial backend, same pattern as the environments. Values are supplied at
  # init time via -backend-config (see backend.tfbackend.example) so that no
  # subscription or storage account identifiers are hardcoded in the repository.
  # The state key for this root is bootstrap.tfstate.
  backend "azurerm" {}
}
