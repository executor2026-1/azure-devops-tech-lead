variable "subscription_id" {
  description = "Azure subscription ID. When null, the ARM_SUBSCRIPTION_ID environment variable is used."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Short project prefix used in resource names."
  type        = string
  default     = "tlead"
}

variable "environment" {
  description = "Environment name. Part of every resource name and of the OIDC trust subject."
  type        = string

  validation {
    condition     = contains(["dev", "prod", "staging"], var.environment)
    error_message = "environment must be one of dev, prod, staging."
  }
}

variable "location" {
  description = "Azure region for all environment resources."
  type        = string
  default     = "swedencentral"
}

variable "owner" {
  description = "Owning team, applied as a tag."
  type        = string
  default     = "devops"
}

variable "cost_center" {
  description = "Cost center tag used for billing reports."
  type        = string
  default     = "platform"
}

variable "resource_group_name" {
  description = "Resource group owned by this environment. Created by bootstrap (authorization boundary for OIDC identities)."
  type        = string
}

variable "identity_name" {
  description = "Name of the user-assigned managed identity created by the shared root configuration."
  type        = string
}

variable "identity_resource_group_name" {
  description = "Resource group of the runtime managed identity."
  type        = string
}

variable "acr_name" {
  description = "Name of the shared Azure Container Registry."
  type        = string
}

variable "acr_resource_group_name" {
  description = "Resource group of the shared Azure Container Registry."
  type        = string
}

variable "container_image" {
  description = "Full container image reference. Leave empty to use <shared-acr>/api:<image_tag>."
  type        = string
  default     = ""
}

variable "image_tag" {
  description = "Image tag used when container_image is empty. Overridden by CI with the commit SHA."
  type        = string
  default     = "placeholder"
}

variable "cpu" {
  description = "CPU cores for the container."
  type        = number
  default     = 0.5
}

variable "memory" {
  description = "Memory for the container, e.g. 1Gi."
  type        = string
  default     = "1Gi"
}

variable "min_replicas" {
  description = "Minimum replicas. 0 enables scale-to-zero."
  type        = number
  default     = 0
}

variable "max_replicas" {
  description = "Maximum replicas."
  type        = number
  default     = 3
}

variable "enable_ingress" {
  description = "Expose the container over HTTP(S)."
  type        = bool
  default     = true
}

variable "external_enabled" {
  description = "Expose the app to the public internet."
  type        = bool
  default     = true
}

variable "target_port" {
  description = "Container listening port. DEV uses the public placeholder image, which listens on 80; the real API port must be confirmed with the application team."
  type        = number
  default     = 80
}

variable "env_vars" {
  description = "Non-secret environment variables."
  type        = map(string)
  default     = {}
}

variable "key_vault_secrets" {
  description = "Map of environment variable name => Key Vault secret name. No secret values are stored in Terraform."
  type        = map(string)
  default     = {}
}

variable "enable_app_insights" {
  description = "Create a workspace-based Application Insights instance."
  type        = bool
  default     = false
}

variable "kv_purge_protection" {
  description = "Enable Key Vault purge protection. Kept enabled in every environment so secrets cannot be permanently purged; note that a deleted vault name stays reserved for the retention window."
  type        = bool
  default     = true
}

variable "kv_soft_delete_retention_days" {
  description = "Key Vault soft-delete retention in days."
  type        = number
  default     = 7
}

variable "log_retention_days" {
  description = "Log Analytics retention in days."
  type        = number
  default     = 30
}

variable "log_daily_quota_gb" {
  description = "Daily Log Analytics ingestion cap in GB."
  type        = number
  default     = 1
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}
