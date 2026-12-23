# GitHub

Settings of the public repositories only: `homelab` (merge options, a ruleset on `main`, the
`production` environment used by the Terraform apply identity) and `home-infra` (archived).
State key: `github.tfstate`. Private repositories are on purpose not managed here: their names
would be public, and so would plan output of a public repository.

- Auth: the `GITHUB_TOKEN` environment variable, never a file:
  `GITHUB_TOKEN=$(gh auth token) task tf:plan DIR=github`.
- `secrets.sops.env` only holds the Azure IDs the state backend needs.
- Repository variables for the Claude review workflow (`ANTHROPIC_*`, identifiers of the federation rule, not secrets) are managed here with `github_actions_variable`. The Anthropic side (workspace, service account, issuer, rule) was created in the Claude Console.
