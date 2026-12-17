variable "subscription_id" {
  description = "Azure subscription ID. When null, ARM_SUBSCRIPTION_ID is used."
  type        = string
  default     = null
}

variable "tenant_id" {
  description = "Entra ID tenant ID. When null, ARM_TENANT_ID / AZURE_TENANT_ID is used."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Short project prefix used in resource names."
  type        = string
  default     = "tlead"
}

variable "location" {
  description = "Azure region for resource groups."
  type        = string
  default     = "westeurope"
}

variable "state_location" {
  description = "Azure region for the Terraform state storage account. Defaults to var.location. Set it separately when the resource group region is unavailable to new subscriptions (West Europe is; see https://aka.ms/locationineligible)."
  type        = string
  default     = null
}

variable "owner" {
  description = "Owning team, applied as a tag."
  type        = string
  default     = "devops"
}

variable "state_resource_group_name" {
  description = "Resource group that holds the Terraform state storage account."
  type        = string
  default     = "tlead-tfstate-rg"
}

variable "state_storage_account_name" {
  description = "Globally unique name of the Terraform state storage account (3-24 lowercase alphanumeric chars)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.state_storage_account_name))
    error_message = "state_storage_account_name must be 3-24 lowercase alphanumeric characters."
  }
}

variable "state_container_name" {
  description = "Blob container that holds Terraform state files."
  type        = string
  default     = "tfstate"
}

variable "state_replication_type" {
  description = "Storage replication for the state account. GRS is the default for regional resilience."
  type        = string
  default     = "GRS"

  validation {
    condition     = contains(["LRS", "GRS", "RAGRS", "ZRS", "GZRS"], var.state_replication_type)
    error_message = "state_replication_type must be one of LRS, GRS, RAGRS, ZRS, GZRS."
  }
}

variable "state_soft_delete_days" {
  description = "Retention for deleted state blobs/containers (recovery window)."
  type        = number
  default     = 30

  validation {
    condition     = var.state_soft_delete_days >= 1 && var.state_soft_delete_days <= 365
    error_message = "state_soft_delete_days must be between 1 and 365."
  }
}

variable "state_keys" {
  description = "State blobs to pre-create. Each one gets its own scoped RBAC assignments."
  type        = list(string)
  default     = ["dev.tfstate", "prod.tfstate", "shared.tfstate"]
}

variable "github_organization" {
  description = "GitHub organisation or user that owns the repository."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository name (without the organisation prefix)."
  type        = string
}

variable "github_owner_id" {
  description = "Numeric GitHub owner (user or organisation) ID used in immutable OIDC subject claims. Leave null only for legacy name-based subjects."
  type        = string
  default     = null

  validation {
    condition     = var.github_owner_id == null || can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "github_owner_id must be a numeric ID when set."
  }
}

variable "github_repository_id" {
  description = "Numeric GitHub repository ID used in immutable OIDC subject claims. Leave null only for legacy name-based subjects."
  type        = string
  default     = null

  validation {
    condition     = var.github_repository_id == null || can(regex("^[0-9]+$", var.github_repository_id))
    error_message = "github_repository_id must be a numeric ID when set."
  }
}

variable "dev_environment_name" {
  description = "GitHub Environment name for DEV. Used in the OIDC subject: repo:<org>/<repo>:environment:dev."
  type        = string
  default     = "dev"
}

variable "prod_environment_name" {
  description = "GitHub Environment name for PROD. Used in the OIDC subject: repo:<org>/<repo>:environment:prod."
  type        = string
  default     = "prod"
}

variable "dev_resource_group_name" {
  description = "Resource group for the DEV environment."
  type        = string
  default     = "tlead-dev-rg"
}

variable "prod_resource_group_name" {
  description = "Resource group for the PROD environment."
  type        = string
  default     = "tlead-prod-rg"
}

variable "shared_resource_group_name" {
  description = "Resource group for shared platform resources (container registry)."
  type        = string
  default     = "tlead-shared-rg"
}

variable "tags" {
  description = "Additional tags applied to platform resources."
  type        = map(string)
  default     = {}
}
