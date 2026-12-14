output "acr_id" {
  description = "Resource ID of the shared container registry."
  value       = module.container_registry.id
}

output "acr_name" {
  description = "Name of the shared container registry."
  value       = module.container_registry.name
}

output "acr_login_server" {
  description = "Login server of the shared container registry."
  value       = module.container_registry.login_server
}

output "dev_identity_name" {
  description = "Name of the DEV runtime managed identity."
  value       = module.dev_identity.name
}

output "dev_identity_principal_id" {
  description = "Principal ID of the DEV runtime managed identity."
  value       = module.dev_identity.principal_id
}

output "prod_identity_name" {
  description = "Name of the PROD runtime managed identity."
  value       = module.prod_identity.name
}

output "prod_identity_principal_id" {
  description = "Principal ID of the PROD runtime managed identity."
  value       = module.prod_identity.principal_id
}
