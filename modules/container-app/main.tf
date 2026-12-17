terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }
}

locals {
  # Container Apps secret names must be lowercase alphanumeric with hyphens.
  secret_names = {
    for env_var, secret_name in var.key_vault_secrets :
    env_var => lower(replace(env_var, "_", "-"))
  }
}

resource "azurerm_container_app_environment" "this" {
  name                       = var.environment_name
  location                   = var.location
  resource_group_name        = var.resource_group_name
  log_analytics_workspace_id = var.log_analytics_workspace_id
  tags                       = var.tags

  # Azure creates the default Consumption profile even when no workload_profile
  # block is configured, and the provider then plans to remove it on every run.
  # Declaring the Consumption profile explicitly matches what Azure returns.
  # minimum_count/maximum_count are intentionally omitted: they are not
  # supported for Consumption profiles and the API always returns 0, which
  # would itself cause drift.
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_container_app" "this" {
  name                         = var.name
  container_app_environment_id = azurerm_container_app_environment.this.id
  resource_group_name          = var.resource_group_name
  revision_mode                = "Single"
  # Azure reports the default Consumption profile in state; when the
  # environment declares it explicitly, leaving this unset produces a
  # perpetual plan diff. Pin it to the profile declared above.
  workload_profile_name = "Consumption"
  tags                  = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }

  dynamic "registry" {
    for_each = var.registry == null ? [] : [var.registry]

    content {
      server   = registry.value.server
      identity = var.identity_id
    }
  }

  dynamic "ingress" {
    for_each = var.enable_ingress ? [1] : []

    content {
      external_enabled = var.external_enabled
      target_port      = var.target_port
      transport        = "auto"

      traffic_weight {
        percentage      = 100
        latest_revision = true
      }
    }
  }

  dynamic "secret" {
    for_each = var.key_vault_secrets

    content {
      name                = local.secret_names[secret.key]
      key_vault_secret_id = "${var.key_vault_id}/secrets/${secret.value}"
      identity            = var.identity_id
    }
  }

  template {
    min_replicas = var.min_replicas
    max_replicas = var.max_replicas

    container {
      name   = "app"
      image  = var.image
      cpu    = var.cpu
      memory = var.memory

      dynamic "env" {
        for_each = var.env_vars

        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.key_vault_secrets

        content {
          name        = env.key
          secret_name = local.secret_names[env.key]
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = var.max_replicas >= var.min_replicas
      error_message = "max_replicas must be greater than or equal to min_replicas."
    }
  }
}
