# Azure

Resource group, the Terraform state storage account (container `tf-backend`), an empty
Key Vault and the "GitHub OIDC Integration" Entra app with its role assignments.
State key: `global.tfstate`.

- Secrets: `secrets.sops.env` (`ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`). Needs `az login`.
- Run with `task tf:plan DIR=azure`.
- The Key Vault holds backup passwords written by hand. Terraform never reads or writes
  secrets, so no secret value reaches the state.
- `github_oidc_homelab.tf`: two OIDC identities for GitHub Actions on this repo, plan (read
  only) and apply (landing page resource group only). No secrets. This stack is applied
  locally, never from CI. The old `GitHub OIDC Integration` app (home-infra) is still here
  and can be removed once CI works.
