terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "this" {
  #checkov:skip=CKV_AZURE_109:Firewall rules (default_action=Deny) are incompatible with CI runners and the public Container Apps environment; private networking is out of scope.
  #checkov:skip=CKV_AZURE_189:Disabling public network access requires a private endpoint; the public Container Apps environment and GitHub-hosted runners need the public endpoint.
  #checkov:skip=CKV2_AZURE_32:Private endpoint for Key Vault is out of scope (no private networking in this platform).
  name                          = var.name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = var.purge_protection_enabled
  soft_delete_retention_days    = var.soft_delete_retention_days
  public_network_access_enabled = true

  network_acls {
    default_action = "Allow"
    bypass         = "AzureServices"
  }

  tags = var.tags
}
