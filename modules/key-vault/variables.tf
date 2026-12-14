variable "name" {
  description = "Key Vault name (globally unique, 3-24 alphanumeric and hyphens)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,22}[a-z0-9]$", var.name))
    error_message = "Key Vault name must be 3-24 chars, lowercase alphanumeric or hyphens, starting with a letter."
  }
}

variable "resource_group_name" {
  description = "Resource group that owns the vault."
  type        = string
}

variable "location" {
  description = "Azure region for the vault."
  type        = string
}

variable "purge_protection_enabled" {
  description = "Purge protection. Enable in PROD so a deleted vault cannot be purged during the retention window."
  type        = bool
  default     = false
}

variable "soft_delete_retention_days" {
  description = "Soft-delete retention window in days (7-90)."
  type        = number
  default     = 7

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "tags" {
  description = "Tags applied to the vault."
  type        = map(string)
  default     = {}
}
