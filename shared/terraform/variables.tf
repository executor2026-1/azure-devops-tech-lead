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

variable "location" {
  description = "Azure region for shared resources."
  type        = string
  default     = "swedencentral"
}

variable "owner" {
  description = "Owning team, applied as a tag."
  type        = string
  default     = "devops"
}

variable "shared_resource_group_name" {
  description = "Resource group that holds shared platform resources. Created by bootstrap."
  type        = string
}

variable "dev_resource_group_name" {
  description = "DEV resource group (created by bootstrap). Hosts the DEV runtime identity."
  type        = string
}

variable "prod_resource_group_name" {
  description = "PROD resource group (created by bootstrap). Hosts the PROD runtime identity."
  type        = string
}

variable "acr_name" {
  description = "Globally unique Azure Container Registry name."
  type        = string
  default     = "tleadacr"
}

variable "acr_sku" {
  description = "Azure Container Registry SKU."
  type        = string
  default     = "Basic"
}

variable "tags" {
  description = "Additional tags applied to shared resources."
  type        = map(string)
  default     = {}
}
