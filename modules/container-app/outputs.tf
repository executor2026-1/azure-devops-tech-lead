output "container_app_id" {
  description = "Resource ID of the Container App."
  value       = azurerm_container_app.this.id
}

output "container_app_name" {
  description = "Container App name."
  value       = azurerm_container_app.this.name
}

output "environment_id" {
  description = "Resource ID of the Container Apps environment."
  value       = azurerm_container_app_environment.this.id
}

output "environment_default_domain" {
  description = "Default domain of the Container Apps environment."
  value       = azurerm_container_app_environment.this.default_domain
}

output "fqdn" {
  description = "Public FQDN of the latest revision, or null when ingress is disabled."
  value       = var.enable_ingress ? azurerm_container_app.this.latest_revision_fqdn : null
}

output "latest_revision_name" {
  description = "Name of the active revision. Useful as a deployment smoke-check signal."
  value       = azurerm_container_app.this.latest_revision_name
}
