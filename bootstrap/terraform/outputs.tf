output "tenant_id" {
  description = "Entra ID tenant ID (value for the GitHub variable AZURE_TENANT_ID)."
  value       = data.azurerm_client_config.current.tenant_id
}

output "subscription_id" {
  description = "Azure subscription ID (value for the GitHub variable AZURE_SUBSCRIPTION_ID)."
  value       = data.azurerm_client_config.current.subscription_id
}

output "state_resource_group_name" {
  description = "Resource group holding Terraform state (GitHub variable TF_STATE_RG)."
  value       = azurerm_resource_group.state.name
}

output "state_storage_account_name" {
  description = "Storage account holding Terraform state (GitHub variable TF_STATE_SA)."
  value       = azurerm_storage_account.state.name
}

output "state_container_prefix" {
  description = "Prefix for per-environment state containers (GitHub variable TF_STATE_CONTAINER). Environment roots use <prefix>-dev, <prefix>-prod and <prefix>-shared."
  value       = var.state_container_name
}

output "state_containers" {
  description = "State container per root. Bootstrap state stays in <prefix>."
  value = merge(
    { bootstrap = azurerm_storage_container.state.name },
    { for env, container in azurerm_storage_container.env : env => container.name }
  )
}

output "environment_resource_group_names" {
  description = "Resource groups per environment (dev, prod, shared)."
  value       = { for key, rg in azurerm_resource_group.env : key => rg.name }
}

output "client_id_plan" {
  description = "Client ID of the read-only plan identity (GitHub variable AZURE_CLIENT_ID_PLAN)."
  value       = azuread_application.github["plan"].client_id
}

output "client_id_dev" {
  description = "Client ID of the DEV deploy identity (GitHub variable AZURE_CLIENT_ID_DEV)."
  value       = azuread_application.github["dev"].client_id
}

output "client_id_prod" {
  description = "Client ID of the PROD deploy identity (GitHub variable AZURE_CLIENT_ID_PROD)."
  value       = azuread_application.github["prod"].client_id
}
