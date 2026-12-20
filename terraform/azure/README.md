# Azure

Resource group, the Terraform state storage account (container `tf-backend`), an empty
Key Vault and the "GitHub OIDC Integration" Entra app with its role assignments.
State key: `global.tfstate`.

- Secrets: `secrets.sops.env` (`ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`). Needs `az login`.
- Run with `task tf:plan DIR=azure`.
- The Key Vault holds backup passwords written by hand. Terraform never reads or writes
  secrets, so no secret value reaches the state.
- The GitHub OIDC credentials still point at the old `home-infra` repo. Update them when
  CI is added here.
