variable "name" {
  description = "Container App name."
  type        = string
}

variable "environment_name" {
  description = "Container Apps environment name."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the environment and the app."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace that receives environment and app logs."
  type        = string
}

variable "identity_id" {
  description = "User-assigned managed identity used for ACR pull and Key Vault secret references."
  type        = string
}

variable "image" {
  description = "Container image reference, including tag or digest."
  type        = string
}

variable "registry" {
  description = "Optional private registry the image is pulled from. When null, the image is treated as publicly available and no registry credentials are configured."
  type = object({
    server = string
  })
  default = null
}

variable "cpu" {
  description = "CPU cores allocated to the container."
  type        = number
  default     = 0.5

  validation {
    condition     = contains([0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2], var.cpu)
    error_message = "cpu must be one of the values supported by Container Apps (0.25 to 2.0 in 0.25 steps)."
  }
}

variable "memory" {
  description = "Memory allocated to the container, e.g. 1Gi."
  type        = string
  default     = "1Gi"
}

variable "min_replicas" {
  description = "Minimum number of replicas. 0 enables scale-to-zero (acceptable in DEV, not in PROD)."
  type        = number
  default     = 0

  validation {
    condition     = var.min_replicas >= 0 && var.min_replicas <= 25
    error_message = "min_replicas must be between 0 and 25."
  }
}

variable "max_replicas" {
  description = "Maximum number of replicas."
  type        = number
  default     = 3

  validation {
    condition     = var.max_replicas >= 1 && var.max_replicas <= 25
    error_message = "max_replicas must be between 1 and 25."
  }
}

variable "enable_ingress" {
  description = "Expose the app over HTTP(S). Disable for worker-style containers."
  type        = bool
  default     = true
}

variable "external_enabled" {
  description = "Expose the app to the public internet. Set to false for internal-only services."
  type        = bool
  default     = true
}

variable "target_port" {
  description = "Container port that receives traffic. Placeholder: must match the application's listening port."
  type        = number
  default     = 8080
}

variable "env_vars" {
  description = "Plain (non-secret) environment variables. Never put credentials here."
  type        = map(string)
  default     = {}
}

variable "key_vault_secrets" {
  description = "Map of environment variable name => Key Vault secret name. Values are resolved at runtime by the Container App identity; secret values never appear in Terraform state."
  type        = map(string)
  default     = {}
}

variable "key_vault_id" {
  description = "Key Vault resource ID used to build secret references. Required when key_vault_secrets is not empty."
  type        = string
  default     = null

  validation {
    condition     = length(var.key_vault_secrets) == 0 || var.key_vault_id != null
    error_message = "key_vault_id must be provided when key_vault_secrets is not empty."
  }
}

variable "tags" {
  description = "Tags applied to the environment and the app."
  type        = map(string)
  default     = {}
}
