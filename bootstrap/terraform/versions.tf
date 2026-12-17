terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
  }

  # Bootstrap deliberately starts with LOCAL state: it creates the storage
  # account that will hold every other state file. The partial backend block is
  # in backend.tf; after the first apply create backend.tfbackend from
  # backend.tfbackend.example and run: terraform init -migrate-state
}
