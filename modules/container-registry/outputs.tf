output "id" {
  description = "Resource ID of the registry (used as role-assignment scope)."
  value       = azurerm_container_registry.this.id
}

output "name" {
  description = "Registry name."
  value       = azurerm_container_registry.this.name
}

output "login_server" {
  description = "Registry login server, e.g. tleadacr.azurecr.io."
  value       = azurerm_container_registry.this.login_server
}
