terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }
}

resource "azurerm_container_registry" "this" {
  #checkov:skip=CKV_AZURE_139:Public endpoint required: the (public) Container Apps environment pulls images over the internet. Private Link needs a private CAE, out of scope.
  #checkov:skip=CKV_AZURE_163:Image vulnerability scanning is a Defender for Containers subscription-level setting, not a Terraform resource.
  #checkov:skip=CKV_AZURE_164:Content trust (image signing) requires the Premium SKU; Basic is chosen deliberately for cost. Tracked in WORK_PLAN.md.
  #checkov:skip=CKV_AZURE_165:Geo-replication requires the Premium SKU and a multi-region topology that this platform does not have.
  #checkov:skip=CKV_AZURE_166:Image quarantine requires the Premium SKU plus Defender; tracked in WORK_PLAN.md.
  #checkov:skip=CKV_AZURE_167:Untagged-manifest retention policy requires the Premium SKU; tracked in WORK_PLAN.md.
  #checkov:skip=CKV_AZURE_233:Zone redundancy requires the Premium SKU (and zone-redundant Container Apps); tracked in WORK_PLAN.md.
  #checkov:skip=CKV_AZURE_237:Dedicated data endpoints require the Premium SKU with Private Link; tracked in WORK_PLAN.md.
  name                          = var.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = var.sku
  admin_enabled                 = var.admin_enabled
  public_network_access_enabled = var.public_network_access_enabled
  tags                          = var.tags
}
