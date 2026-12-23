# TFLint, strictest settings. One config for every stack under terraform/.
# Run: task tf:lint (all stacks) or task tf:lint DIR=azure
# Plugins are installed by `tflint --init` (task tf:lint does it).

config {
  call_module_type    = "all"
  force               = false
  disabled_by_default = false
}

# Language rules: all of them, including the opinionated ones (naming, documented
# variables and outputs, typed variables, standard module structure, ...).
plugin "terraform" {
  enabled = true
  preset  = "all"
  version = "0.17.0"
  source  = "github.com/terraform-linters/tflint-ruleset-terraform"
}

# azurerm provider rules (invalid SKUs, VM sizes, ...). Used by the azure and landing stacks.
plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# No ruleset exists for the cloudflare, azuread, azurecaf and github providers.
