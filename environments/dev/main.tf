locals {
  name_prefix = "${var.prefix}-${var.environment}"

  tags = merge(
    {
      environment = var.environment
      managed_by  = "terraform"
      owner       = var.owner
      cost_center = var.cost_center
    },
    var.tags
  )
}

# The resource group, the runtime identity and the shared registry are created
# by the bootstrap and shared root configurations. Environment state references
# them read-only; it never manages them (see docs/architecture.md, ADR-004).
data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

data "azurerm_user_assigned_identity" "app" {
  name                = var.identity_name
  resource_group_name = var.identity_resource_group_name
}

data "azurerm_container_registry" "shared" {
  name                = var.acr_name
  resource_group_name = var.acr_resource_group_name
}

locals {
  acr_login_server = data.azurerm_container_registry.shared.login_server

  # Placeholder image handling: when container_image is empty the module falls
  # back to the shared registry, which requires a real image to be pushed first.
  container_image = coalesce(var.container_image, "${local.acr_login_server}/api:${var.image_tag}")

  # Only configure registry credentials when the image actually lives in the
  # shared registry. This keeps a public placeholder image deployable.
  container_registry = startswith(local.container_image, "${local.acr_login_server}/") ? { server = local.acr_login_server } : null
}

module "monitoring" {
  source = "../../modules/monitoring"

  name                = "${local.name_prefix}-law"
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location
  retention_in_days   = var.log_retention_days
  daily_quota_gb      = var.log_daily_quota_gb
  enable_app_insights = var.enable_app_insights
  tags                = local.tags
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                       = "${local.name_prefix}-kv"
  resource_group_name        = data.azurerm_resource_group.this.name
  location                   = var.location
  purge_protection_enabled   = var.kv_purge_protection
  soft_delete_retention_days = var.kv_soft_delete_retention_days
  tags                       = local.tags
}

module "container_app" {
  source = "../../modules/container-app"

  name                       = "${local.name_prefix}-ca"
  environment_name           = "${local.name_prefix}-cae"
  resource_group_name        = data.azurerm_resource_group.this.name
  location                   = var.location
  log_analytics_workspace_id = module.monitoring.workspace_id
  identity_id                = data.azurerm_user_assigned_identity.app.id
  image                      = local.container_image
  registry                   = local.container_registry
  cpu                        = var.cpu
  memory                     = var.memory
  min_replicas               = var.min_replicas
  max_replicas               = var.max_replicas
  enable_ingress             = var.enable_ingress
  external_enabled           = var.external_enabled
  target_port                = var.target_port
  env_vars                   = var.env_vars
  key_vault_secrets          = var.key_vault_secrets
  key_vault_id               = module.key_vault.id
  tags                       = local.tags
}

# Runtime access to secrets: the Container App identity may read secrets, nothing more.
resource "azurerm_role_assignment" "kv_secrets_user" {
  scope                = module.key_vault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = data.azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}
