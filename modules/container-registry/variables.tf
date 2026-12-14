variable "name" {
  description = "Globally unique registry name (alphanumeric, 5-50 chars)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{5,50}$", var.name))
    error_message = "ACR name must be 5-50 lowercase alphanumeric characters."
  }
}

variable "resource_group_name" {
  description = "Resource group that owns the registry."
  type        = string
}

variable "location" {
  description = "Azure region for the registry."
  type        = string
}

variable "sku" {
  description = "Registry SKU. Basic is sufficient for an API image in training/dev; Standard enables webhooks and higher throughput."
  type        = string
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "sku must be one of Basic, Standard, Premium."
  }
}

variable "admin_enabled" {
  description = "Keep the admin account disabled: image pulls use managed identity, never a static registry password."
  type        = bool
  default     = false
}

variable "public_network_access_enabled" {
  description = "Public network access. Disabling it requires private endpoints and a private Container Apps environment, which is out of scope here."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags applied to the registry."
  type        = map(string)
  default     = {}
}
