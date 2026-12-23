terraform {
  required_version = "~> 1.15"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "4.81.0"
    }

    azuread = {
      source  = "hashicorp/azuread"
      version = "3.10.0"
    }

    azurecaf = {
      source  = "aztfmod/azurecaf"
      version = "1.2.34"
    }
  }
}

provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }

    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }

    virtual_machine {
      delete_os_disk_on_deletion     = true
      skip_shutdown_and_force_delete = false
    }
  }

  subscription_id = var.subscription_id
  tenant_id       = var.tenant_id

  # Shared key access is disabled on the state storage account, so use Entra ID for the data plane
  storage_use_azuread = true

  resource_provider_registrations = "core"
}

provider "azuread" {
  tenant_id = var.tenant_id
}
