terraform {
  backend "azurerm" {
    storage_account_name = "sttfbackendisxuq"
    container_name       = "tf-backend"
    key                  = "landing-static-web-app.tfstate"
    use_azuread_auth     = true
  }
}
