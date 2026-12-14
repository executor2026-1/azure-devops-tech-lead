output "id" {
  description = "Resource ID of the vault (used as role-assignment scope)."
  value       = azurerm_key_vault.this.id
}

output "name" {
  description = "Vault name."
  value       = azurerm_key_vault.this.name
}

output "uri" {
  description = "Vault DNS URI, e.g. https://tlead-dev-kv.vault.azure.net/."
  value       = azurerm_key_vault.this.vault_uri
}
