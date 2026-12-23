terraform {
  backend "azurerm" {
    storage_account_name = "sttfbackendisxuq"
    container_name       = "tf-backend"
    key                  = "github.tfstate"
    use_azuread_auth     = true
  }
}
