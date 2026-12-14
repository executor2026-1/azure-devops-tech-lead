variable "name" {
  description = "Log Analytics workspace name. Application Insights (when enabled) is named <name>-appi."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that owns the workspace."
  type        = string
}

variable "location" {
  description = "Azure region for the workspace."
  type        = string
}

variable "sku" {
  description = "Log Analytics SKU."
  type        = string
  default     = "PerGB2018"
}

variable "retention_in_days" {
  description = "Log retention. DEV keeps the free-tier-friendly minimum, PROD keeps longer history for incident analysis."
  type        = number
  default     = 30

  validation {
    condition     = var.retention_in_days >= 30 && var.retention_in_days <= 730
    error_message = "retention_in_days must be between 30 and 730."
  }
}

variable "daily_quota_gb" {
  description = "Daily ingestion cap in GB. Acts as a cost guardrail; -1 disables the cap."
  type        = number
  default     = 1
}

variable "enable_app_insights" {
  description = "Create a workspace-based Application Insights instance. Container Apps does not require it for basic logging, so it is opt-in."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to monitoring resources."
  type        = map(string)
  default     = {}
}
