output "resource_group_name" {
  description = "Resource group of the environment."
  value       = data.azurerm_resource_group.this.name
}

output "container_app_name" {
  description = "Container App name."
  value       = module.container_app.container_app_name
}

output "container_app_fqdn" {
  description = "Public FQDN of the Container App (null when ingress is disabled)."
  value       = module.container_app.fqdn
}

output "container_app_latest_revision" {
  description = "Active revision name, used as a deployment smoke-check signal."
  value       = module.container_app.latest_revision_name
}

output "container_apps_environment_id" {
  description = "Container Apps environment resource ID."
  value       = module.container_app.environment_id
}

output "key_vault_uri" {
  description = "Key Vault URI (used to build secret references)."
  value       = module.key_vault.uri
}

output "log_analytics_workspace_id" {
  description = "Log Analytics workspace resource ID."
  value       = module.monitoring.workspace_id
}

output "identity_principal_id" {
  description = "Principal ID of the runtime managed identity in use."
  value       = data.azurerm_user_assigned_identity.app.principal_id
}

output "acr_login_server" {
  description = "Shared registry login server referenced by this environment."
  value       = local.acr_login_server
}
