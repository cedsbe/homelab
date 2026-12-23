# Plan

Status on 2026-12-18: the cluster runs (one node, `m70q`, Talos v1.14.8, Kubernetes v1.37.1) and every Argo CD app is Synced and Healthy.

- Running: Cilium with Gateway API, cert-manager with a Let's Encrypt wildcard certificate, Sealed Secrets, OpenEBS, Metrics Server, the Intel GPU device plugin.
- Media: Jellyfin works (a QSV encode was tested in the pod). qBittorrent, Prowlarr, Sonarr and Radarr are deployed and a hardlink between `/data/torrents` and a library folder was tested. Connecting them to each other is done in their UIs and not tracked here: Prowlarr feeds Radarr and Sonarr, both use qBittorrent, and both have a Jellyfin connection ("Update Library" on import, upgrade and rename). Jellyfin real-time monitoring is off on the NFS libraries.
- Network: the Rogers gateway is in bridge mode and a UniFi Dream Router 7 routes the LAN.
- Next: the quick-win policies and default-deny network policies for the media apps (see [policies.md](policies.md)), then the Tailscale subnet router.

## 1. Finish the local setup

- [x] `mise install && mise lock`, commit `mise.lock` (mise must be up to date, old builds fail Sigstore checks)
- [x] `task helm:deps`, commit `kubernetes/infra/network/cilium/Chart.lock`
- [x] `age-keygen -o .age/keys.txt`, put the public key in `.sops.yaml`, back up the private key outside the repo
- [x] Fill the placeholders:
  - [x] free IP range outside the DHCP range: `kubernetes/infra/network/lb-pool/ip-pool.yaml`
  - [x] Gateway IP: `kubernetes/infra/network/gateway/gw-internal.yaml`
  - [x] NAS IP and NFS share path: `kubernetes/apps/media/jellyfin/deployment.yaml`
  - [x] repo URL in `kubernetes/argocd/` files
- [x] Pin exact versions: Cilium, Argo CD chart, Jellyfin image
- [x] Commit, create the public `cedsbe/homelab` repo on GitHub, push

## 2. Prepare the hardware

- [x] Confirm the M70q machine type, update the BIOS
- [x] Build the Talos ISO from `talos/schematic.yaml`, keep the schematic ID in Git
- [x] Write `talos/topf.yaml` following the topf docs (pin the topf version)
- [x] Apply config, bootstrap etcd, fetch kubeconfig

## 3. Network (Rogers gateway in bridge mode, UniFi Dream Router 7)

- [x] Confirm subnet and DHCP range
- [x] Rogers gateway in bridge mode, UDR7 routing the same `10.0.0.0/24`, DHCP `10.0.0.64` to `10.0.0.127`
- [x] `jellyfin.k8s.ghiot.ca` resolves to the private Gateway IP at home, through every resolver tested (the Rogers rebinding protection is gone, no local DNS record needed)
- [x] Static IP for the node (`10.0.0.128`, outside the DHCP range)
- [x] Port forward `6881` TCP and UDP on the UDR7 to the qBittorrent peer Service (`10.0.0.205`). The Service answers on the LAN, an incoming peer connection from the internet is not confirmed yet.

## 4. Add to the repo

Order matters: each item depends on the ones before it.

- [x] Sealed Secrets, then back up its sealing key outside the repo
- [x] cert-manager
- [x] Cloudflare API token as a SealedSecret (`Zone:DNS:Edit` and `Zone:Zone:Read` on `ghiot.ca`), then the ClusterIssuer (`cloudflare-cluster-issuer`)
- [x] OpenEBS hostpath
- [x] Metrics Server plus kubelet-serving-cert-approver (pin both versions)
- [x] arr stack deployed: Prowlarr, Sonarr, Radarr, qBittorrent (shared `/data` mount, hardlinks tested)
- [ ] Network and cluster policies (review, findings and order in [policies.md](policies.md)):
  - [ ] Quick wins: HTTP to HTTPS redirect (qBittorrent answers on plain HTTP today), no ServiceAccount token on media pods, PodSecurity labels in Git, memory limits, `LimitRange`
  - [ ] `media`: default-deny Cilium network policies, audit mode with Hubble first, then enforce
  - [ ] NFS through a PV and PVC so `media` can enforce PodSecurity `restricted`
  - [ ] Network policies for the other namespaces
  - [ ] `ValidatingAdmissionPolicy` for the conventions in AGENTS.md (warn first, then deny)
  - [ ] Argo CD projects `infra` and `apps`, lock the `default` project
  - [ ] Talos ingress firewall (last, lockout risk)
- [x] Intel GPU device plugin for Jellyfin QSV
- [ ] Media quality and size defaults for a 2 TB NAS (plan, numbers and open decisions in [media-quality.md](media-quality.md)):
  - [x] Decided: cap 33 MB/min, x265 allowed, Configarr for config as code (CronJob in dry-run until the diff is reviewed)
  - [x] Quality definitions, TRaSH profiles and custom formats applied by Configarr (profiles "HD Bluray + WEB" in Radarr, "WEB-1080p" in Sonarr). Naming not synced yet (new downloads only)
  - [x] Seed ratio 2 for TorrentLeech (set in Prowlarr, synced to both apps), qBittorrent global ratio limit 2 with action pause, categories `radarr` and `sonarr` with Automatic Torrent Management and save paths `/data/torrents/radarr` and `/data/torrents/sonarr`, minimum free space 50 GB in both apps (all set in the apps, not in Git). Still open: confirm the TorrentLeech rule and maybe add a seed time backstop
  - [x] Naming: TRaSH Jellyfin formats set through Configarr (`media_naming`), renaming on, existing files untouched
  - [x] Library imported in Radarr and Sonarr, Sonarr tested end to end
  - [ ] Test one movie end to end in Radarr (search, download, import, Jellyfin refresh)
- [ ] Tailscale subnet router advertising only the Gateway /32
- [ ] Later: VolSync backups (NAS and R2, test a restore), VictoriaMetrics, tuppr, external-dns
- [x] Git hooks with prek (`.pre-commit-config.yaml`, 2026-12-23): hygiene, gitleaks, plaintext secret guards, yamllint, prettier, rumdl, shellcheck, shfmt, terraform fmt and validate, tflint, cspell, schemas, kubeconform, trivy, actionlint, zizmor. Accepted trivy findings are in `.trivyignore.yaml` with reasons
- [ ] Follow-ups to the hooks (suggested 2026-12-23):
  - [x] CI as the real enforcement: `.github/workflows/lint.yml` runs the secret scan on the whole history and `task lint:all` on every pull request and push to main, with the tools pinned by mise (actions pinned by SHA, read only token, zizmor online audit as a separate step). Not yet seen running on GitHub, check the first run
  - [ ] Require the `Lint` check in the `protect-main` ruleset (`terraform/github`). A required status check also rejects direct pushes to main (a pushed commit has no check result yet), so it only works with a pull request flow. Decide first: keep direct pushes and rely on the failure notification, or move to pull requests
  - [ ] Signed commits: SSH or GPG signing, then the built-in `check-signed-commit` pre-push hook and a `required_signatures` rule in the `github` stack
  - [ ] Renovate supply chain: `minimumReleaseAge` of about 3 days, and `helpers:pinGitHubActionDigests` for the future workflows (zizmor requires pinned actions)
  - [ ] Jellyfin hardening, the one HIGH trivy finding: non-root with the render group for QSV, `readOnlyRootFilesystem` with writable `/config`, `/cache` and `/tmp`. Test a QSV transcode afterwards. Remove the two Jellyfin entries from `.trivyignore.yaml` when done (see [policies.md](policies.md) item 8)
  - [ ] Stricter Kubernetes policy checks: kube-linter or Kyverno rules for the repo conventions (drop ALL, memory limits, `runAsNonRoot`). Trivy skips LOW findings (CPU limits, uid below 10000) on purpose
  - [ ] Dependency vulnerability scanning: trivy filesystem scan or OSV-Scanner (the hooks only check misconfigurations and secrets)

## 5. Archiving `cedsbe/home-infra` (done 2026-12-20)

- [x] Live Terraform moved to `terraform/` (cloudflare, azure, landing), same state keys, plans empty. Details in [TF-MOVE.md](TF-MOVE.md)
- [x] New limited GitHub OIDC identities for this repo (plan and apply), old app removed
- [x] Renovate disabled there and its PRs closed
- [x] Old secrets: the Cloudflare token and the GitHub token were already invalid, n8n went with its app, Pocket ID and Argo CD died with the old cluster and were not reused
- [x] README link added, repository archived
- [ ] Optional: make `home-infra` private (the git-crypt blobs and history stay readable by anyone holding the old key)
- [x] GitHub managed with Terraform (`terraform/github`, public repositories only): repo settings, a ruleset on `main` (no force push or deletion, linear history), the `production` environment
- [ ] CI for Terraform here, plan only (workflow `.github/workflows/terraform.yml`, uses the plan OIDC identity):
  - Pull requests: `fmt -check`, `validate` and `tflint` for every directory, and `plan` with the plan identity for `cloudflare`, `landing` and `azure`, one comment per directory. `github` is not planned in CI (it needs a GitHub token with admin rights).
  - No apply in GitHub CI, for any directory. Every apply is run locally with `task tf:apply`, after reading the plan in the pull request. The reasons: `azure` holds the identities, the role assignments and the state account, so an identity able to apply it could grant itself more rights, and `github` holds the ruleset and the environment that guard CI.
  - Linting is done in `.github/workflows/lint.yml` (see section 4), which also covers `terraform fmt`, `validate` and `tflint`. Reuse its steps (checkout without credentials, `jdx/mise-action`, pinned SHAs) for `terraform.yml`, which then only adds the plans. Add `.github/zizmor.yml` if a rule needs an exception.
  - Needs: the sops age key and the Cloudflare token as repository secrets (read only plan scope for Cloudflare), the plan identity client ID and the tenant and subscription IDs as repository variables (outputs of the `azure` stack), `concurrency` per directory, no `continue-on-error`, and pinned action versions (Renovate bumps them).
  - Consequence to decide later: the apply identity (`homelab Terraform apply`) and the `production` environment are then unused. Remove them from the `azure` and `github` stacks, or keep them for a future apply job.

## 6. Open decisions

- Where Home Assistant runs: separate device (recommended), a VM on the Synology if it supports Virtual Machine Manager, or in-cluster with `hostNetwork: true`. Depends on the Synology model.
- Whether to add External Secrets with Azure Key Vault later (optional exercise)

## 7. Ideas for later

Kargo, Argo Rollouts, Tetragon, Crossplane, OpenTelemetry, Pocket ID SSO for Argo CD, Kyverno, vCluster, KEDA, a Go operator, Immich, Paperless-ngx, Homepage, Gatus.
