terraform {
  backend "azurerm" {
    storage_account_name = "sttfbackendisxuq"
    container_name       = "tf-backend"
    key                  = "cloudflare.tfstate"
    use_azuread_auth     = true
  }
}
