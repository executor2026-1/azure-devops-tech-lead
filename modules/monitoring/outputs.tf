output "workspace_id" {
  description = "Resource ID of the Log Analytics workspace (used by the Container Apps environment)."
  value       = azurerm_log_analytics_workspace.this.id
}

output "workspace_name" {
  description = "Log Analytics workspace name."
  value       = azurerm_log_analytics_workspace.this.name
}

output "app_insights_id" {
  description = "Application Insights resource ID, or null when disabled."
  value       = var.enable_app_insights ? azurerm_application_insights.this[0].id : null
}

output "app_insights_connection_string" {
  description = "Application Insights connection string, or null when disabled. Sensitive: store in Key Vault, never in Container App plain env vars."
  value       = var.enable_app_insights ? azurerm_application_insights.this[0].connection_string : null
  sensitive   = true
}
