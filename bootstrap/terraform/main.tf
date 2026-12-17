data "azurerm_client_config" "current" {}
data "azuread_client_config" "current" {}

locals {
  tags = merge(
    {
      environment = "platform"
      managed_by  = "terraform"
      owner       = var.owner
    },
    var.tags
  )

  # The state storage account may need a different region than the resource
  # groups: West Europe is closed to new subscriptions (aka.ms/locationineligible)
  # and that restriction applies to resource creation, not to resource groups.
  state_location = coalesce(var.state_location, var.location)

  # Resource groups are created here, not in the environment roots, because a
  # resource group is the authorization boundary of the OIDC identities: the
  # identity cannot create the scope it is later authorized on. See ADR-004.
  resource_groups = {
    dev    = var.dev_resource_group_name
    prod   = var.prod_resource_group_name
    shared = var.shared_resource_group_name
  }

  # GitHub repositories created after 2026-07-15 emit immutable OIDC subject
  # claims that include the owner and repository IDs:
  #   repo:<owner>@<owner_id>/<repo>@<repo_id>:...
  # Older repositories use the name-based format unless they opted in.
  # Set github_owner_id and github_repository_id for immutable repositories.
  github_subject_prefix = (
    var.github_owner_id != null && var.github_repository_id != null
    ? "repo:${var.github_organization}@${var.github_owner_id}/${var.github_repository}@${var.github_repository_id}"
    : "repo:${var.github_organization}/${var.github_repository}"
  )

  # One federated identity per trust relationship. The subject is the only
  # thing that distinguishes them, and it is what prevents a DEV job from
  # obtaining PROD credentials.
  identities = {
    plan = {
      suffix  = "plan"
      subject = "${local.github_subject_prefix}:pull_request"
    }
    dev = {
      suffix  = "dev"
      subject = "${local.github_subject_prefix}:environment:${var.dev_environment_name}"
    }
    prod = {
      suffix  = "prod"
      subject = "${local.github_subject_prefix}:environment:${var.prod_environment_name}"
    }
  }

  # Each environment gets its own container. Terraform's azurerm backend lists
  # blobs in the container during init, so RBAC has to be granted at container
  # scope; a per-environment container keeps DEV and PROD state isolated.
  state_containers = {
    dev    = "${var.state_container_name}-dev"
    prod   = "${var.state_container_name}-prod"
    shared = "${var.state_container_name}-shared"
  }

  # Control-plane permissions. Scoped to resource groups, never to the
  # subscription.
  subscription_scope = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"

  rg_role_assignments = {
    plan_dev_reader    = { identity = "plan", rg = "dev", role = "Reader" }
    plan_prod_reader   = { identity = "plan", rg = "prod", role = "Reader" }
    plan_shared_reader = { identity = "plan", rg = "shared", role = "Reader" }
    dev_contributor    = { identity = "dev", rg = "dev", role = "Contributor" }
    dev_rbac_admin     = { identity = "dev", rg = "dev", role = "Role Based Access Control Administrator" }
    dev_shared_reader  = { identity = "dev", rg = "shared", role = "Reader" }
    prod_contributor   = { identity = "prod", rg = "prod", role = "Contributor" }
    prod_rbac_admin    = { identity = "prod", rg = "prod", role = "Role Based Access Control Administrator" }
    prod_shared_reader = { identity = "prod", rg = "shared", role = "Reader" }
  }

  # Data-plane permissions on state. Container-level scoping is required by the
  # azurerm backend (it lists blobs during init). Separate containers mean the
  # DEV identity has no role on the PROD state container at all.
  state_role_assignments = {
    plan_dev    = { identity = "plan", env = "dev" }
    plan_prod   = { identity = "plan", env = "prod" }
    plan_shared = { identity = "plan", env = "shared" }
    dev_dev     = { identity = "dev", env = "dev" }
    prod_prod   = { identity = "prod", env = "prod" }
  }
}

resource "azurerm_resource_group" "state" {
  name     = var.state_resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "env" {
  for_each = local.resource_groups

  name     = each.value
  location = var.location
  tags     = merge(local.tags, { environment = each.key })
}

resource "azurerm_storage_account" "state" {
  #checkov:skip=CKV_AZURE_59:GitHub-hosted runners need the public endpoint; a private endpoint requires self-hosted runners. The data plane is Entra-only (shared keys disabled), the container is private and blob versioning + soft delete are on.
  #checkov:skip=CKV_AZURE_33:Queue service is not used by Terraform state; logging for it would add cost with no value.
  #checkov:skip=CKV2_AZURE_33:Private endpoint for the state account is out of scope (GitHub-hosted runners).
  #checkov:skip=CKV2_AZURE_1:Customer-managed keys for state encryption are out of scope; Microsoft-managed keys with TLS 1.2 are used.
  name                            = var.state_storage_account_name
  resource_group_name             = azurerm_resource_group.state.name
  location                        = local.state_location
  account_tier                    = "Standard"
  account_replication_type        = var.state_replication_type
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  public_network_access_enabled   = true
  shared_access_key_enabled       = false

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = var.state_soft_delete_days
    }

    container_delete_retention_policy {
      days = var.state_soft_delete_days
    }
  }

  tags = local.tags
}

# Bootstrap's own state lives in this container. Environment state uses
# dedicated containers below.
resource "azurerm_storage_container" "state" {
  #checkov:skip=CKV2_AZURE_21:Storage Insights blob logging is not enabled for the Terraform state account; access is auditable via the Activity Log, and blob versioning plus soft delete provide recovery. Tracked in WORK_PLAN.md.
  name                  = var.state_container_name
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# Dedicated state container per environment. The azurerm backend lists blobs in
# the container during init, so a container-scoped role is the least privilege
# that works; separate containers preserve DEV/PROD state isolation.
resource "azurerm_storage_container" "env" {
  #checkov:skip=CKV2_AZURE_21:Storage Insights blob logging is not enabled for the Terraform state account; access is auditable via the Activity Log, and blob versioning plus soft delete provide recovery. Tracked in WORK_PLAN.md.
  for_each = local.state_containers

  name                  = each.value
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azuread_application" "github" {
  for_each = local.identities

  display_name     = "gh-${var.github_repository}-${each.value.suffix}"
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  tags = ["terraform", "github-oidc", each.value.suffix]
}

resource "azuread_service_principal" "github" {
  for_each = azuread_application.github

  client_id = each.value.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "github" {
  for_each = local.identities

  application_id = azuread_application.github[each.key].id
  display_name   = "github-${each.value.suffix}"
  description    = "GitHub Actions OIDC trust for ${each.value.subject}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  #checkov:skip=CKV_AZURE_249:The subject is built from validated variables (github_organization/github_repository plus a fixed branch or environment claim), so static analysis cannot resolve it. No wildcards are used.
  subject = each.value.subject
}

resource "azurerm_role_assignment" "rg" {
  for_each = local.rg_role_assignments

  scope                = azurerm_resource_group.env[each.value.rg].id
  role_definition_name = each.value.role
  principal_id         = azuread_service_principal.github[each.value.identity].object_id
  principal_type       = "ServicePrincipal"
}

# The azurerm provider calls Microsoft.App/containerApps/listSecrets while
# refreshing a Container App, even when the configuration defines no secrets.
# Reader does not include that action. A custom role with only this one action
# keeps the plan identity read-only in the control plane instead of granting
# Container Apps Operator, whose wildcard also allows log streaming and exec.
resource "azurerm_role_definition" "container_app_secrets_reader" {
  name        = "${var.prefix}-container-app-secrets-reader"
  scope       = local.subscription_scope
  description = "Allows the Terraform plan identity to refresh Container Apps that the provider reads with listSecrets. One action only."

  permissions {
    actions     = ["Microsoft.App/containerApps/listSecrets/action"]
    not_actions = []
  }

  assignable_scopes = [local.subscription_scope]
}

resource "azurerm_role_assignment" "plan_container_app_secrets" {
  for_each = toset(["dev", "prod"])

  scope              = azurerm_resource_group.env[each.value].id
  role_definition_id = azurerm_role_definition.container_app_secrets_reader.role_definition_resource_id
  principal_id       = azuread_service_principal.github["plan"].object_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "state" {
  for_each = local.state_role_assignments

  scope                = azurerm_storage_container.env[each.value.env].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_service_principal.github[each.value.identity].object_id
  principal_type       = "ServicePrincipal"
}
