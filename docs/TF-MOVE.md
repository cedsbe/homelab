# Terraform move: home-infra to homelab

Plan written 2026-12-19 from a read of `cedsbe/home-infra` at commit `ba9e2a0` (2026-07-22). Nothing here has been run. The git-crypt files (`*.secrets.auto.tfvars`, `backend.config`, `.env`) were not readable, so their values are unknown.

Full review with reasoning: [home-infra Terraform review](https://claude.ai/artifact/GahffSZ93SX8Y1AaD5pHym).

## Current Azure facts (read with `az` on 2026-12-19)

Metadata only, no secret values. Subscription `home-infra`, region westeurope.

| Item | Value |
|---|---|
| Resource groups | `home-infra-rg-main`, `home-infra-rg-landing`, `personal-landing-page-rg-main` (empty, check whether Terraform manages it, else delete) |
| State storage account | `sttfbackendisxuq` (Standard_LRS), container `tf-backend` |
| Key Vault | `home-infra-kv-main-bypne` (RBAC on, purge protection on) |
| Static Web App | `home-infra-swa-landing` (Free), repo `cedsbe/personal-landing-page`, custom domain `www.ghiot.be` |

State blobs in `tf-backend` (no leases):

| Key | Size | Last modified | Fate |
|---|---|---|---|
| `global.tfstate` | 55 KB | 2026-07-28 | Move (the azure/global key is `global.tfstate`, not `azure.tfstate`) |
| `cloudflare.tfstate` | 26 KB | 2026-06-03 | Move |
| `landing-static-web-app.tfstate` | 8 KB | 2026-06-03 | Move |
| `kubernetes.tfstate` | 2.9 MB | 2026-07-16 | Drop, snapshot first (old Talos PKI) |
| `windows.tfstate` | 42 KB | 2026-06-03 | Drop, snapshot first |

Findings:

- The state account has **no protection**: blob versioning off, soft delete off for blobs and containers, shared key access on, public blob access allowed. Turn on versioning and a 30 day soft delete before any other change.
- Of the six Entra apps, only `GitHub OIDC Integration` and `n8n Outlook Integration` came from Terraform. `Claude for Outlook`, `Claude for Microsoft 365`, `P2P Server` and `ConnectSyncProvisioning_HSV-DC0` are not Terraform's and stay out of the move.
- The GitHub OIDC app has Contributor on the whole subscription, plus Blob Data Contributor on the state account and Key Vault Secrets Officer. Its federated subjects are the two home-infra ones.
- Cedric is Owner of the subscription, with Blob Data Owner and Key Vault Administrator, so local plans and applies work with `az login`.

### Cloudflare facts (read with `cf` on 2026-12-19)

- Four zones in scope, all active: `ghiot.be`, `ghiot.ca`, `ghiot.net` and `hlbear.xyz`. Only `ghiot.be` and `ghiot.net` came from Terraform before. All four are managed now: DNS records and email routing for `ghiot.be`, `ghiot.net` and `ghiot.ca`, and the zone settings of all four. `hlbear.xyz` has no records.
- `ghiot.ca` has 6 records: the wildcard `*.k8s.ghiot.ca` A record to `10.0.0.200` (comment "Private Gateway IP", TTL auto, not proxied), three MX records, the SPF TXT and one DKIM TXT of Cloudflare email routing. Nothing else, no `_acme-challenge` at this moment.
- Email routing is **on** for both `ghiot.ca` with 1 forwarding rule (`ghiot.ca`) and 6 forwarding rules (`ghiot.net`), each matching one literal `to` address. The catch-all is disabled with action `drop` in both zones, so unknown addresses are rejected. Nothing in Terraform manages it, so import `cloudflare_email_routing_settings` and the rules, or keep it manual on purpose. The MX, SPF and DKIM records Cloudflare created for it are the records to import for these zones.
- Zone settings are almost identical on the four zones: `ssl=full` (except **`ghiot.net`: `flexible`**), `always_use_https=off`, `min_tls_version=1.0`, `automatic_https_rewrites=on`, `security_level=medium`, TLS 1.3, HTTP/3, IPv6, email obfuscation and browser check on. **DNSSEC is disabled** on all four. Tighten in code once the plan is empty: `min_tls_version = "1.2"`, `always_use_https = "on"` on the zones with web traffic, `ssl = "full"` (or strict if the origin has a valid certificate) for `ghiot.net`, because `flexible` sends proxied traffic to `home.ghiot.net` in clear text. DNSSEC needs the DS record added at the registrar (OVH for `ghiot.be`), so enable it as a separate step.
- `ghiot.be` apex A record is proxied, its `www` CNAME points to the Static Web App host (not proxied).

### Manual changes already made (2026-12-19), so the state had drift (resolved, see below)

- The Key Vault firewall is removed (no IP rule, default action allow). Terraform still wants `default_action = "Deny"` and the DynDNS IP rule.
- The `n8n Outlook Integration` app (and its service principal) was deleted, as were the Key Vault secrets `n8n-outlook-client-id` and `n8n-outlook-client-secret`. They sit in soft delete, and purge protection means the names stay reserved for the retention period. The vault now holds no secrets.
- `global.tfstate` still lists these resources. Before the first plan in homelab, remove them from state without destroying (`removed` blocks with `destroy = false`, or `terraform state rm`) and delete `azuread_n8n_outlook.tf` and its outputs and variables. Expect `prevent_destroy` on the secrets to block a normal removal, so use the state removal route.
- Decision: **keep the Key Vault** as a backup place for passwords. Terraform manages only the vault and its RBAC roles. Secrets are written by hand (`az keyvault secret set`) and no Terraform resource or data source refers to them, because a data source would store the value in state. If a stack ever needs a value, use the ephemeral `azurerm_key_vault_secret` (Terraform 1.10 or newer), which is never written to state or plan files.

## Principles

- **Move state, do not import.** The backend stays the same Azure storage account and the state keys stay the same (see `docs/PLAN_DONE.md`). Existing resources keep their addresses, so no `import` is needed for them.
- **Code first, unchanged.** Copy the code as it is, get `No changes` from `terraform plan`, then refactor in small steps, one plan at a time.
- **Freeze home-infra first.** Two repos must never apply to the same state.
- **Secrets move to SOPS + age**, following the repo convention: `terraform/<dir>/secrets.sops.env`, read with `sops exec-env` as `CLOUDFLARE_API_TOKEN`, `ARM_*` and `TF_VAR_*`.
- **Import blocks only for what was never managed** (ghiot.ca zone and records, ghiot.net email routing) or for resources that change state later.

## What moves

| home-infra root | State key (check) | Decision | Target |
|---|---|---|---|
| `terraform/azure/global` | `global.tfstate` or `azure.tfstate` | Move | `terraform/azure` |
| `terraform/azure/landing-static-web-app` | from its `backend.config` | Move | `terraform/landing` (merge into `azure` later) |
| `terraform/cloudflare` | `cloudflare.tfstate` | Move, then extend with ghiot.ca | `terraform/cloudflare` |
| `terraform/kubernetes` | `kubernetes.tfstate` | Drop (Proxmox gone, Talos now in topf) | none |
| `terraform/windows` | from its `backend.config` | Drop (AD lab on Proxmox) | none |

The azure/global key was ambiguous (`backend.config.template` says `azure.tfstate`, `main.tf` writes `global.tfstate`). The blob list above settles it: `global.tfstate`.

## Target layout

```text
terraform/
  azure/        # resource group, state storage account, Key Vault, Entra apps (GitHub OIDC, n8n)
    backend.tf  providers.tf  main.tf  azuread_github_oidc.tf  azuread_n8n_outlook.tf
    variables.tf  outputs.tf  azure.auto.tfvars  secrets.sops.env  .terraform.lock.hcl
  landing/      # Static Web App for www.ghiot.be
  cloudflare/   # zones, DNS and email routing: ghiot.be, ghiot.net, ghiot.ca, hlbear.xyz
  .tflint.hcl
```

Not copied: the per-root Taskfiles (replaced by `tf:*` tasks in the root `Taskfile.yml`), `README.md` per root (rewrite short), `*.template` files, `backend.config*`, `*.secrets.auto.tfvars`, `.env`.

## Phase 0: prerequisites

- [ ] On your machine, in a clone of home-infra: `git-crypt unlock`, then note the values in `terraform/*/backend.config`, `terraform/*/*/backend.config`, `*.secrets.auto.tfvars` and `terraform/cloudflare/.env`. Do not copy the files themselves.
- [ ] `az login` with an account that has Storage Blob Data Contributor on the state storage account (state uses Entra auth, `use_azuread_auth = true`).
- [ ] Pin Terraform in `.mise.toml` (today `terraform = "latest"`): use the version home-infra CI uses, `1.15.8`, or newer. Add `tflint`. Then `mise lock`.
- [ ] Enable blob versioning and 30 day soft delete on `sttfbackendisxuq` (see findings), before the snapshots.
- [ ] Check the Terraform version that last wrote each state (`terraform_version` in the pulled state). Homelab must use that version or newer, never older.
- [ ] Snapshot every state before touching anything, from home-infra. Use `umask 077`, and check each encrypted file decrypts before deleting the plaintext:

```sh
for d in azure/global azure/landing-static-web-app cloudflare kubernetes windows; do
  (cd terraform/$d && terraform init -backend-config=backend.config -input=false >/dev/null \
    && terraform state pull > "/tmp/$(echo $d | tr / -).tfstate")
done
```

Encrypt the snapshots with age (`age -r <your public key> -o x.tfstate.age x.tfstate`), keep them outside both repos, delete the plaintext. They contain the n8n client secret, Talos PKI and a Proxmox token.

Rollback rule: if any plan is not empty, stop. Nothing has been applied, and home-infra still works against the same state.

Suggested order: `cloudflare` first (lowest risk, highest value: ghiot.ca), then `azure`, then `landing`. One directory at a time, with an empty plan before the next.

## Phase 1: freeze home-infra

- [ ] Disable the workflow: `gh workflow disable "Terraform Azure Global Workflow" -R cedsbe/home-infra` (its apply step never ran, but a plan still takes a state lock).
- [x] Disable Renovate there and close its PRs (done, see `docs/PLAN_DONE.md`).
- [ ] From now on, run Terraform only from homelab.

## Phase 2: copy the code as it is

Per directory (`azure`, `landing`, `cloudflare`):

1. Copy the `.tf` files, the non-secret `*.auto.tfvars` and `.terraform.lock.hcl`.
2. Write a full backend block with the values from the old `backend.config`. None of them is secret (access needs Entra RBAC), so no partial config file:

```hcl
terraform {
  backend "azurerm" {
    storage_account_name = "<from old backend.config>"
    container_name       = "tf-backend"
    key                  = "<same key as today>"
    use_azuread_auth     = true
  }
}
```

3. Create `secrets.sops.env` (matches the `.sops.yaml` rule) and encrypt it with `sops -e -i`. Issue **new** Cloudflare and GitHub tokens now instead of copying the old ones from git-crypt, and revoke the old ones (see Phase 6):

| Directory | Variables |
|---|---|
| `azure` | `ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`, `TF_VAR_dynamic_dns_home_fqdn`, `TF_VAR_n8n_outlook_redirect_uris` (JSON list) |
| `landing` | `ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`, `TF_VAR_github_token` |
| `cloudflare` | `CLOUDFLARE_API_TOKEN`, `TF_VAR_zone_ids` (JSON map, until Phase 4), `TF_VAR_records_private` (JSON map) |

`subscription_id` and `tenant_id` can stay null in Terraform: the azurerm and azuread providers read `ARM_*`.

4. In `azure`, add this before the first plan, otherwise Terraform wants to write `backend.config` into the repo:

```hcl
removed {
  from = local_file.backend_config
  lifecycle {
    destroy = false
  }
}
```

Keep the `local` provider until this removal has been applied once, then delete the `local_file.backend_config` resource and the provider.

5. Run:

```sh
task tf:init DIR=azure
task tf:plan DIR=azure
```

Expected: `No changes`, except the removal of `local_file.backend_config` from state, the n8n and Key Vault drift described above, and the Key Vault firewall. Do not apply anything until the plan only shows changes you understand.

### Expected trouble in `azure`

The Key Vault firewall was removed by hand (see Manual changes), so the DynDNS lookup and the `network_acls` block no longer match reality. Fix them in code in the first PR: set `default_action = "Allow"` with RBAC only and drop the `dns` provider.

## Phase 3: clean-ups with no state moves

One change per PR, each with its own plan.

- [ ] **Key Vault:** kept, empty for now. Remove the `azurerm_key_vault_secret` resources (n8n) from code and state, keep the vault and RBAC roles, set `default_action = "Allow"` with RBAC only (as it is now), and drop the `dns` provider and the DynDNS lookup. GitHub-hosted runners can never be on an IP allow-list. Never add secret resources or secret data sources.
- [ ] **State storage account:** versioning and soft delete are already on from Phase 0, so put them in code. Add `blob_properties` with `versioning_enabled = true`, `delete_retention_policy { days = 30 }`, `container_delete_retention_policy { days = 30 }`, and set `shared_access_key_enabled = false` (also set `storage_use_azuread = true` in the azurerm provider block, otherwise reads of the account fail), `min_tls_version = "TLS1_2"`, `allow_nested_items_to_be_public = false`. Check the plan is an in-place update, not a replacement.
- [ ] **n8n app:** already deleted by hand. Remove it from state and code as described under Manual changes.
- [ ] **`required_version`:** one value everywhere (`~> 1.15`), matching `.mise.toml`.
- [ ] **Lock files:** `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64` in each directory.
- [ ] **tflint:** copy `.tflint.hcl` from home-infra to `terraform/.tflint.hcl` (terraform preset `all`, azurerm ruleset).

## Phase 4: Cloudflare

- [x] **Zone IDs (done 2026-12-19):** replace `var.zone_ids` with lookups, so they leave the secrets file:

```hcl
data "cloudflare_zone" "this" {
  for_each = toset(["ghiot.be", "ghiot.net", "ghiot.ca", "hlbear.xyz"])
  filter   = { name = each.key }
}
```

and `zone_id = data.cloudflare_zone.this[each.value.zone_name].zone_id` in the records. The values are identical, so the plan stays empty. Check the exact data source arguments for the pinned provider (5.22.0).

- [ ] **Private records:** review `records_private`. Records that are not sensitive move to `cloudflare.auto.tfvars`. The rest stay in `secrets.sops.env`, or move to a `records.sops.yaml` read with the `carlpett/sops` provider.
- [x] **ghiot.ca (done 2026-12-19):** the wildcard `*.k8s.ghiot.ca` and the SPF TXT are imported and managed (`cloudflare.auto.tfvars`). It was not in Terraform before. The `*.k8s.ghiot.ca` record that points to the Gateway (`10.0.0.200`) was created by hand. Import the zone and that record:

```hcl
import {
  to = cloudflare_dns_record.public["k8s.ghiot.ca_wildcard"]
  id = "<zone_id>/<record_id>"
}
```

Add the matching entry to `records_public` first. `terraform plan -generate-config-out=generated.tf` helps for the zone itself. Leave the `_acme-challenge` TXT records alone: cert-manager creates and deletes them.

- [x] **Email routing (ghiot.ca and ghiot.net), done 2026-12-19:** settings, the 7 forwarding rules and the disabled drop catch-all are imported (`email_routing.tf`, rule list in `secrets.sops.env` as `TF_VAR_email_routing_rules`). The MX and DKIM records are read only and owned by the settings resource, so they are not managed separately. Original plan: it is on in both and decided to be managed. Import `cloudflare_email_routing_settings`, every `cloudflare_email_routing_rule` and the catch-all (`cloudflare_email_routing_catch_all`), plus the MX, SPF and DKIM records Cloudflare created. Destination addresses are personal data: keep the rule list in `secrets.sops.env` or a sops file (not in a plain `.auto.tfvars`), and make sure each destination address is already verified in Cloudflare.
- [x] **hlbear.xyz:** looked up and given the zone settings (no records, so nothing else to manage; the zone is not imported as a resource).
- [x] **Zone settings (done 2026-12-19):** `zone_settings.tf` sets `min_tls_version = 1.2`, `always_use_https = on` and `ssl = full` on the four zones (`ghiot.net` was `flexible`). The zones themselves are not Terraform resources, only looked up by name, so a mistake cannot destroy one. DNSSEC is still open: it needs the DS record at the registrar. Original item: read the current settings of each managed zone (`cf zones settings ...`) and put the ones you care about (SSL mode, always HTTPS, DNSSEC) in code so a plan stays empty.
- [ ] **Ownership of k8s.ghiot.ca:** if external-dns comes later, give it `k8s.ghiot.ca` only (with a TXT owner) and remove the wildcard from Terraform at that time. One owner per name.
- [ ] **www CNAME:** today it hardcodes the Static Web App hostname. It is fixed for free when `landing` merges into a stack that can reference `default_host_name` (see Later).

## Phase 5: CI (optional, when wanted)

Local applies are enough to finish the move. When CI is added:

- [ ] Get the new repo ID: `gh api repos/cedsbe/homelab --jq .id`. The current federated credentials use the immutable form `repo:cedsbe@8707686/home-infra@1032130197:...`, which will not match homelab.
- [x] Two identities instead of one (done, with narrower rights than this table, see Progress):

| Identity | Federated subject | Rights |
|---|---|---|
| tf-plan | `pull_request` on homelab | Reader on the subscription, Storage Blob Data Contributor on the `tf-backend` container (state lease), Key Vault Secrets User, Graph `Application.Read.All` |
| tf-apply | `environment:production` on homelab | Contributor on the resource groups, Storage Blob Data Contributor on the container, Key Vault Secrets Officer, Graph `Application.ReadWrite.OwnedBy` and owner of the apps it manages |

- [ ] Drop the `Application Administrator` directory role and the subscription-wide Contributor from the current app once tf-apply works.
- [ ] Workflow: GitHub-hosted runners, matrix over changed `terraform/*` directories, `fmt -check` (failing), `validate`, `tflint`, `plan -out=tfplan` on PR with one comment per directory, apply of the reviewed plan on main behind the `production` environment, `concurrency: tf-<dir>`. No `continue-on-error`.
- [ ] Age key for CI as an environment secret, so the PR job cannot decrypt apply-only values.

## Phase 6: retire home-infra

- [ ] **Dropped states:** do not run `terraform destroy` for `kubernetes` and `windows` (Proxmox is gone, the provider would fail). Keep the encrypted snapshots from Phase 0, then, once versioning and soft delete are on and the snapshots are verified readable (and the Talos PKI in `kubernetes.tfstate` is confirmed not to be used by the current cluster), delete the blobs: `az storage blob delete --auth-mode login --account-name <sa> -c tf-backend -n <key>`.
- [x] **Old federated credentials (done 2026-12-19):** remove `github-oidc-home-infra-pr` and `github-oidc-home-infra-main` once homelab CI works (or right away if CI stays local).
- [ ] **Rotate what sat in the public repo behind git-crypt:** the Cloudflare API token, the GitHub token for the Static Web App, the n8n client secret (bump `rotate_when_changed`), the Pocket ID and Argo CD secrets if still in use. The Proxmox token is moot. Anyone with an old git-crypt key can still decrypt history.
- [x] README link to homelab, then `gh repo archive cedsbe/home-infra` (done, see `docs/PLAN_DONE.md`).

## Taskfile

`tf:plan` exists. Suggested siblings, same pattern:

```yaml
  tf:init:
    desc: "Terraform init. Usage: task tf:init DIR=cloudflare"
    requires: { vars: [DIR] }
    dir: terraform/{{.DIR}}
    cmds:
      - sops exec-env secrets.sops.env 'terraform init -input=false'

  tf:apply:
    desc: "Terraform apply. Usage: task tf:apply DIR=cloudflare"
    requires: { vars: [DIR] }
    dir: terraform/{{.DIR}}
    interactive: true
    cmds:
      - sops exec-env secrets.sops.env 'terraform apply'

  tf:check:
    desc: Format check, validate and lint every Terraform directory
    cmds:
      - terraform fmt -check -recursive terraform
      - for d in terraform/*/; do (cd "$d" && terraform init -backend=false -input=false >/dev/null && terraform validate) || exit 1; done
      - cd terraform && tflint --recursive --config="$PWD/.tflint.hcl"
```

## Later (not part of the move)

- Merge `landing` into `azure` or a new `edge` stack: `import` blocks in the destination, `removed { lifecycle { destroy = false } }` in the source, then delete the old state. Expect a diff on `repository_token` after import.
- Split the state storage account into a `bootstrap` stack the same way.
- New stacks when the decisions are made: `github` (homelab repo, rulesets, `production` environment, Argo CD deploy key, `archived = true` on home-infra), `tailscale` (ACL policy, tags, split DNS for `k8s.ghiot.ca`, the subnet router's auth key), `auth0` or Pocket ID clients for Argo CD and kubectl, Cloudflare R2 bucket for VolSync.
- `terraform test` with `mock_provider` for the DNS record maps (proxied records need TTL 1, MX needs a priority).

## Not validated

- The backend values of the old `backend.config` (the storage account and keys above were read from Azure, not from the file).
- That every plan is empty after the copy, in particular for `landing` (`repository_token` is not in state the same way) and for the Key Vault secrets.
- The Cloudflare v5 data source arguments and import ID formats.
- The email routing rule addresses (types and counts known), and how the Cloudflare v5 provider represents the settings above.

## Progress

- 2026-12-19, `cloudflare`: moved, plan empty, `ghiot.ca`, email routing and zone settings added. Done except DNSSEC.
- 2026-12-19, `azure` (state key `global.tfstate`): moved. The n8n app, its service principal, password and Key Vault secrets, plus `local_file.backend_config`, were forgotten by state with `removed` blocks (nothing destroyed). The DynDNS lookup, the `dns` and `local` providers and the Key Vault firewall block are gone from the code. The only change applied was the `Scope = global` tag on the storage account. The plan is empty. `required_version` is now `~> 1.15`.
- 2026-12-19, `azure` storage account hardening: shared key access off, Entra ID default, TLS 1.2 minimum, no public blobs, blob versioning and 30 day soft delete in code (`storage_use_azuread = true` in the provider). The state still works for `azure` and `cloudflare`.
- 2026-12-19, `azure` OIDC for CI (`github_oidc_homelab.tf`), limited access, no secrets: **tf-plan** (`pull_request` on homelab): Reader on the subscription, Storage Blob Data Contributor on the `tf-backend` container only (needed for the state lease), Graph `Application.Read.All` and `RoleManagement.Read.Directory`. **tf-apply** (`environment:production`): Contributor on `home-infra-rg-landing` only, plus the same state container role. The `azure` stack itself is applied locally by the owner, never from CI, so neither identity can change the state account, Key Vault or identities. The subjects use the immutable `repo:cedsbe@8707686/homelab@1495567962` form. Client IDs are outputs of the stack. Not done yet: the GitHub `production` environment and the workflow.
- 2026-12-19, `landing` (state key `landing-static-web-app.tfstate`): moved, plan empty. The GitHub token variable is gone: `repository_url`, `repository_branch` and `repository_token` are left out of the code and ignored, because the provider needs a token to set them and the API never returns it. Never add a token to this stack.
- **Rotate the GitHub token** that sat in the old git-crypt file (`github_token` of the landing stack): it was printed in plain text in a Claude session on 2026-12-19. Revoke it in GitHub (Settings, Developer settings, personal access tokens).
- 2026-12-19, home-infra frozen: the Terraform and local runner workflows are disabled, Renovate is disabled in `renovate.json` (PR #709) and its 10 open PRs are closed. The old `GitHub OIDC Integration` app is removed from the `azure` stack and deleted in Entra, with its two federated credentials, three role assignments (subscription Contributor, state Blob Data Contributor, Key Vault Secrets Officer) and the Application Administrator assignment. The `kubernetes` and `windows` state blobs are deleted (blob versions are kept 30 days, and the age-encrypted snapshots in `~/tf-state-snapshots/` stay as the permanent record). Still open: rotate the old secrets, archive home-infra.
- 2026-12-23, provider updates done on top of main (Renovate branches are stale after the move, so each bump was applied on main, locks regenerated with `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64`, and planned before merging): cloudflare 5.30.0, azuread 3.10.0, azurecaf 2.0.0, and azurerm 5.16.0 (PR #18, the replaced Renovate PR #17 is closed). Plans of `azure` and `landing` are empty after azurerm v5. The one breaking change that hit this code: `azurerm_storage_container.resource_manager_id` is removed in v5, the two state container role assignments use `.id` now. Other v5 changes checked and not affecting it: resource providers are no longer auto-registered (Storage, KeyVault, Web, Resources and Authorization are already registered on the subscription, so a new stack that needs another provider must register it with `resource_providers_to_register`), the Key Vault already sets `rbac_authorization_enabled`, and the static web app has no identity block. No resource change was applied, so a real apply under v5 is not validated yet.
