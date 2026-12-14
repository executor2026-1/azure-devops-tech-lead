locals {
  tags = merge(
    {
      environment = "shared"
      managed_by  = "terraform"
      owner       = var.owner
    },
    var.tags
  )
}

data "azurerm_resource_group" "shared" {
  name = var.shared_resource_group_name
}

data "azurerm_resource_group" "dev" {
  name = var.dev_resource_group_name
}

data "azurerm_resource_group" "prod" {
  name = var.prod_resource_group_name
}

module "container_registry" {
  source = "../../modules/container-registry"

  name                = var.acr_name
  resource_group_name = data.azurerm_resource_group.shared.name
  location            = var.location
  sku                 = var.acr_sku
  tags                = local.tags
}

# The runtime identities live in the shared state because the AcrPull grant on
# the shared registry needs both the registry and the identity's principal ID.
# Keeping them in one root configuration keeps the dependency graph acyclic
# (see docs/architecture.md, ADR-004).
module "dev_identity" {
  source = "../../modules/identity"

  name                = "${var.prefix}-dev-id"
  resource_group_name = data.azurerm_resource_group.dev.name
  location            = var.location
  tags                = merge(local.tags, { environment = "dev" })
}

module "prod_identity" {
  source = "../../modules/identity"

  name                = "${var.prefix}-prod-id"
  resource_group_name = data.azurerm_resource_group.prod.name
  location            = var.location
  tags                = merge(local.tags, { environment = "prod" })
}

resource "azurerm_role_assignment" "dev_acr_pull" {
  scope                = module.container_registry.id
  role_definition_name = "AcrPull"
  principal_id         = module.dev_identity.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "prod_acr_pull" {
  scope                = module.container_registry.id
  role_definition_name = "AcrPull"
  principal_id         = module.prod_identity.principal_id
  principal_type       = "ServicePrincipal"
}
