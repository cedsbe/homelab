terraform {
  backend "azurerm" {
    storage_account_name = "sttfbackendisxuq"
    container_name       = "tf-backend"
    key                  = "global.tfstate"
    use_azuread_auth     = true
  }
}
