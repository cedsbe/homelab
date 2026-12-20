# -----------------------------------------------------------------------------
# GitHub OIDC identities for the homelab repository, with limited access
# -----------------------------------------------------------------------------
# Two identities, no secrets:
#   tf-plan  runs on pull requests: read only on Azure and Entra, plus access to the state blob.
#   tf-apply runs on the "production" environment: Contributor on the landing page resource
#            group only, plus access to the state blob. The `azure` stack (state account, Key
#            Vault, these identities) is applied locally by the owner, never from CI.
# The subject claims use the immutable repository ID form that GitHub issues for this account.

locals {
  github_homelab_subject_prefix = "repo:cedsbe@8707686/homelab@1495567962"
}

data "azuread_application_published_app_ids" "well_known" {}

data "azuread_service_principal" "msgraph" {
  client_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
}

data "azurerm_resource_group" "landing" {
  name = "home-infra-rg-landing"
}

#region tf-plan
resource "azuread_application" "tf_plan" {
  display_name = "homelab Terraform plan (read only)"
  description  = "GitHub Actions OIDC identity that runs terraform plan on pull requests of cedsbe/homelab"
  tags         = [for k, v in var.tags : "${k}:${v}"]
}

resource "azuread_service_principal" "tf_plan" {
  client_id = azuread_application.tf_plan.client_id
  tags      = [for k, v in var.tags : "${k}:${v}"]
}

resource "azuread_application_federated_identity_credential" "tf_plan_pull_request" {
  application_id = azuread_application.tf_plan.id
  display_name   = "github-homelab-pull-request"
  description    = "cedsbe/homelab pull requests"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = "${local.github_homelab_subject_prefix}:pull_request"
}

resource "azurerm_role_assignment" "tf_plan_reader" {
  scope                = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
  role_definition_name = "Reader"
  principal_id         = azuread_service_principal.tf_plan.object_id
}

# Writing the state blob is needed for the state lease, even for a plan.
resource "azurerm_role_assignment" "tf_plan_state" {
  scope                = azurerm_storage_container.tf_backend.resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_service_principal.tf_plan.object_id
}

# Read only access to Entra, so a plan can refresh the applications and directory roles.
resource "azuread_app_role_assignment" "tf_plan_graph" {
  for_each = toset(["Application.Read.All", "RoleManagement.Read.Directory"])

  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids[each.key]
  principal_object_id = azuread_service_principal.tf_plan.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}
#endregion tf-plan

#region tf-apply
resource "azuread_application" "tf_apply" {
  display_name = "homelab Terraform apply (landing page)"
  description  = "GitHub Actions OIDC identity that runs terraform apply on the production environment of cedsbe/homelab"
  tags         = [for k, v in var.tags : "${k}:${v}"]
}

resource "azuread_service_principal" "tf_apply" {
  client_id = azuread_application.tf_apply.client_id
  tags      = [for k, v in var.tags : "${k}:${v}"]
}

resource "azuread_application_federated_identity_credential" "tf_apply_production" {
  application_id = azuread_application.tf_apply.id
  display_name   = "github-homelab-production"
  description    = "cedsbe/homelab, environment production"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = "${local.github_homelab_subject_prefix}:environment:production"
}

resource "azurerm_role_assignment" "tf_apply_landing" {
  scope                = data.azurerm_resource_group.landing.id
  role_definition_name = "Contributor"
  principal_id         = azuread_service_principal.tf_apply.object_id
}

resource "azurerm_role_assignment" "tf_apply_state" {
  scope                = azurerm_storage_container.tf_backend.resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_service_principal.tf_apply.object_id
}
#endregion tf-apply

output "github_oidc_tf_plan_client_id" {
  description = "Client ID of the plan identity (not a secret), for the GitHub workflow"
  value       = azuread_application.tf_plan.client_id
}

output "github_oidc_tf_apply_client_id" {
  description = "Client ID of the apply identity (not a secret), for the GitHub workflow"
  value       = azuread_application.tf_apply.client_id
}
