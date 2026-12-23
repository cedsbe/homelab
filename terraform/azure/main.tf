locals {
  azurecaf_prefixes = [var.project_name]
  azurecaf_suffixes = []
}

# Data source to get current Azure configuration
data "azurerm_client_config" "current" {}

#region Resource Group
# Resource Group Naming
resource "azurecaf_name" "main" {
  name          = "main"
  resource_type = "azurerm_resource_group"
  prefixes      = local.azurecaf_prefixes
  suffixes      = local.azurecaf_suffixes
  random_length = 0
  clean_input   = true
}

# Resource Group
resource "azurerm_resource_group" "main" {
  name     = azurecaf_name.main.result
  location = var.location
  tags     = var.tags
}
#endregion Resource Group

#region Storage Account for Terraform backend
# Storage Account for Terraform backend
resource "azurecaf_name" "backend" {
  name          = "tf-backend"
  resource_type = "azurerm_storage_account"
  prefixes      = local.azurecaf_prefixes
  suffixes      = local.azurecaf_suffixes
  random_length = 5
  clean_input   = true
}

resource "azurerm_storage_account" "backend" {
  name                     = azurecaf_name.backend.result
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  tags                     = var.tags

  # Hardening: the state is read and written with Entra ID only (use_azuread_auth in the backend)
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  # The state must be recoverable after a bad apply or an accidental delete
  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Add a "tf-backend" container
resource "azurerm_storage_container" "tf_backend" {
  name                  = "tf-backend"
  storage_account_id    = azurerm_storage_account.backend.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

#endregion Storage Account for Terraform backend


#region Key Vault for secrets management
# Key Vault Naming
resource "azurecaf_name" "key_vault" {
  name          = "main"
  resource_type = "azurerm_key_vault"
  prefixes      = local.azurecaf_prefixes
  suffixes      = local.azurecaf_suffixes
  random_length = 5
  clean_input   = true
}

# Key Vault for secrets management
resource "azurerm_key_vault" "main" {
  name                = azurecaf_name.key_vault.result
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  tags                = var.tags

  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = true
  soft_delete_retention_days = 90

  lifecycle {
    prevent_destroy = true
  }

}
