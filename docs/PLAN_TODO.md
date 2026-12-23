# Plan: to do

Status on 2026-12-23: one node (`m70q`, Talos v1.14.8, Kubernetes v1.37.1), all 17 Argo CD apps Synced and Healthy. Finished work is in [PLAN_DONE.md](PLAN_DONE.md).

**Rule:** when a task is finished, move it from this file to [PLAN_DONE.md](PLAN_DONE.md) in the same commit, with the date. Keep this file to open work only.

## Next up

1. Security quick wins and `media` network policies (section 1).
2. Test one movie end to end in Radarr, then the other media checks (section 2).
3. Tailscale subnet router (section 3).
4. Talos and Kubernetes upgrade, PRs #20 and #19 (section 4).

## 1. Network and cluster policies

Review, findings and proposals are in [policies.md](policies.md) (survey of 2026-12-18, nothing implemented or tested yet). Order:

- [ ] Quick wins:
  - [ ] HTTP to HTTPS redirect (finding 2: apps answer on plain HTTP, qBittorrent included)
  - [ ] `automountServiceAccountToken: false` on the five media pods (finding 3)
  - [ ] PodSecurity labels in Git, `warn` and `audit: restricted` first (finding 4)
  - [ ] Memory limits for Argo CD, Cilium and Hubble, a `LimitRange` and a `ResourceQuota` in `media` (finding 5). The media pods already have memory limits.
- [ ] `media`: default-deny Cilium network policies, audit mode with Hubble first, then enforce
- [ ] NFS through a PV and PVC so `media` can enforce PodSecurity `restricted`
- [ ] Network policies for the other namespaces (`kube-system` last)
- [ ] `ValidatingAdmissionPolicy` for the conventions in AGENTS.md (warn first, then deny)
- [ ] Argo CD projects `infra` and `apps`, lock the `default` project
- [ ] Talos ingress firewall (last, lockout risk)
- [ ] Jellyfin hardening (finding 8, the one HIGH trivy finding): non-root with the render group for QSV, `readOnlyRootFilesystem` with writable `/config`, `/cache` and `/tmp`. Test a QSV transcode afterwards, then remove the two Jellyfin entries from `.trivyignore.yaml`
- [ ] Check what policies.md says it did not check: Talos encrypts Secrets in etcd (`secretboxEncryptionSecret`), Argo CD `anonymous.enabled` is off
- [ ] Stricter Kubernetes policy checks in the hooks: kube-linter or Kyverno rules for the repo conventions (drop ALL, memory limits, `runAsNonRoot`). Trivy skips LOW findings (CPU limits, uid below 10000) on purpose
- [ ] Dependency vulnerability scanning: trivy filesystem scan or OSV-Scanner (the hooks only check misconfigurations and secrets)

## 2. Media

Plan, numbers and open decisions: [media-quality.md](media-quality.md).

- [ ] Test one movie end to end in Radarr (search, download, import, Jellyfin refresh). Sonarr is tested end to end.
- [ ] Confirm the TorrentLeech seed rule, and maybe add a seed time backstop (the ratio of 2 is set in Prowlarr and qBittorrent, not in Git)
- [ ] Confirm the TV size caps (assumed 15, 20 and 30 MB/min for WEB-1080p, 10, 12 and 20 for WEB-720p)
- [ ] Confirm that an incoming peer connection reaches qBittorrent from the internet on port 6881 (the forward on the UDR7 exists, the Service answers on the LAN)
- [ ] Jellyfin: tick hardware decoding for HEVC in the playback settings (done in the UI, not in Git)
- [ ] Radarr: PR #6 (7.1.1, pre-release) is on hold. Wait for the stable 7.1.2.11103 image on `ghcr.io/home-operations/radarr`, merge the new Renovate PR after a Radarr backup, then close #6

## 3. Remote access and DNS

- [ ] Tailscale subnet router advertising only the Gateway /32. Needs a Tailscale key, which `.gitleaks.toml` already scans for
- [ ] Optional: DNSSEC for `ghiot.be`, `ghiot.ca`, `ghiot.net` and `hlbear.xyz` (Cloudflare signs, then the DS record goes to each registrar, OVH for `ghiot.be`)

## 4. Updates

Renovate opens the PRs, nothing here auto-merges.

- [ ] Talos and Kubernetes: PR #20 (Talos 1.15.0, touches `topf.yaml`, `Taskfile.yml`, `.mise.toml` and `mise.lock`) and PR #19 (Kubernetes 1.38.0, `topf.yaml`). Both are minor jumps from 1.14.8 and 1.37.1. Check which Kubernetes versions Talos 1.15 supports, read the release notes, then upgrade by hand with `task talos:upgrade` (it takes an etcd snapshot first). Merge the PRs only when the node runs the new version, `talosctl` stays in step with the node
- [ ] Renovate: add a `minimumReleaseAge` of about 3 days, and consider `config:best-practices` (pins Docker digests and GitHub Actions digests)

## 5. Repository, CI and Terraform

- [ ] CI for Terraform, plan only (workflow `.github/workflows/terraform.yml`, uses the plan OIDC identity). The lint part exists in `.github/workflows/lint.yml`, so this workflow only adds the plans:
  - Pull requests: `plan` with the plan identity for `cloudflare`, `landing` and `azure`, one comment per directory. `github` is not planned in CI (it needs a GitHub token with admin rights).
  - No apply in GitHub CI, for any directory. Every apply is run locally with `task tf:apply`, after reading the plan in the pull request. The reasons: `azure` holds the identities, the role assignments and the state account, so an identity able to apply it could grant itself more rights, and `github` holds the ruleset and the environment that guard CI.
  - Reuse the steps of `lint.yml` (checkout without credentials, `jdx/mise-action`, actions pinned by SHA). Add `.github/zizmor.yml` if a rule needs an exception.
  - Needs: the sops age key and the Cloudflare token as repository secrets (read only plan scope for Cloudflare), the plan identity client ID and the tenant and subscription IDs as repository variables (outputs of the `azure` stack), `concurrency` per directory, no `continue-on-error`.
- [ ] Decide what to do with the apply identity (`homelab Terraform apply`) and the `production` environment, unused while CI never applies. Remove them from the `azure` and `github` stacks, or keep them for a future apply job. The `production` environment has no required reviewer
- [ ] Require the `Lint` check in the `protect-main` ruleset (`terraform/github`). A required status check also rejects direct pushes to main (a pushed commit has no check result yet), so it only works with a pull request flow. Decide first: keep direct pushes and rely on the failure notification, or move to pull requests
- [ ] Signed commits: SSH or GPG signing, then the built-in `check-signed-commit` pre-push hook and a `required_signatures` rule in the `github` stack
- [ ] Optional: make `cedsbe/home-infra` private (the git-crypt blobs and history stay readable by anyone holding the old key)
- [ ] Keep `~/tf-state-snapshots/` (age-encrypted state snapshots, the permanent record of the old stacks) backed up outside the laptop, with the age key stored separately
- [ ] Later, from [TF-MOVE.md](TF-MOVE.md): merge `landing` into `azure` or an `edge` stack, split the state storage account into a `bootstrap` stack, `tailscale` and R2 stacks when decided, `terraform test` for the DNS record maps

## 6. Later

- [ ] VolSync backups (NAS and R2, test a restore)
- [ ] VictoriaMetrics, tuppr, external-dns

## 7. Open decisions

- Where Home Assistant runs: separate device (recommended), a VM on the Synology if it supports Virtual Machine Manager, or in-cluster with `hostNetwork: true`. Depends on the Synology model.
- Whether to add External Secrets with Azure Key Vault later (optional exercise)

## 8. Ideas for later

Kargo, Argo Rollouts, Tetragon, Crossplane, OpenTelemetry, Pocket ID SSO for Argo CD, Kyverno, vCluster, KEDA, a Go operator, Immich, Paperless-ngx, Homepage, Gatus.
