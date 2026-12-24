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
  - [ ] PodSecurity labels in Git: written in `kubernetes/infra/system/namespaces/`, not synced yet. After the sync check the labels with `kubectl get ns --show-labels` and that a privileged pod is refused in `media` (`kubectl -n media run t --image=busybox --privileged --dry-run=server`). Later: `enforce: restricted` for `argocd`, `cert-manager` and `gateway` (they already comply), and for `media` once the NFS volumes are PVCs and Jellyfin runs non-root
  - [ ] Memory limits for Argo CD, Cilium and Hubble, a `LimitRange` and a `ResourceQuota` in `media` (finding 5): the Argo CD limits, the `LimitRange` and the quota are live (2026-12-23, checked on the running pods, media uses 1536Mi of 4Gi requests and 7680Mi of 12Gi limits). Still to do: sync Cilium by hand (the agent restarts, do it when nothing important is running, `argocd app sync cilium --core --server-side`), then `kubectl top` after a week to adjust both. Not covered: the Hubble certificate generation job (the chart has no key for it, it runs for seconds)
- [ ] `media`: default-deny Cilium network policies, audit mode with Hubble first, then enforce
- [ ] NFS through a PV and PVC so `media` can enforce PodSecurity `restricted`
- [ ] Network policies for the other namespaces (`kube-system` last)
- [ ] `ValidatingAdmissionPolicy` for the conventions in AGENTS.md: `pod-baseline` and `homelab-conventions` are live on `Warn` and `Audit` (see DONE), `task test:pod-policy` passes. Still to do:
  - [ ] Fix what the real workloads trigger: Jellyfin is not `runAsNonRoot`, the Argo CD components have no memory limit (the memory limits quick win, in a PR). Then move `homelab-conventions` to `Deny`
  - [ ] Move `pod-baseline` to `Deny` (the namespace labels stay as the second line), after a few days without a surprise
  - [ ] Policies for the workload kinds (Deployment, StatefulSet, CronJob), so a bad manifest fails at `kubectl apply` or at the Argo CD sync and not later as a ReplicaSet event
- [ ] Argo CD projects `infra` and `apps`, lock the `default` project
- [ ] Talos ingress firewall (last, lockout risk)
- [ ] Jellyfin hardening (finding 8, the one HIGH trivy finding): non-root with the render group for QSV, `readOnlyRootFilesystem` with writable `/config`, `/cache` and `/tmp`. Test a QSV transcode afterwards, then remove the two Jellyfin entries from `.trivyignore.yaml`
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

Renovate opens the PRs. Only the phase 1 allowlist (see below and `renovate.json`) auto-merges, everything else is merged by hand.

- [ ] Talos and Kubernetes: PR #20 (Talos 1.15.0, touches `topf.yaml`, `Taskfile.yml`, `.mise.toml` and `mise.lock`) and PR #19 (Kubernetes 1.38.0, `topf.yaml`). Both are minor jumps from 1.14.8 and 1.37.1. Check which Kubernetes versions Talos 1.15 supports, read the release notes, then upgrade by hand with `task talos:upgrade` (it takes an etcd snapshot first). Merge the PRs only when the node runs the new version, `talosctl` stays in step with the node

### Renovate auto-merge, from low risk to high risk

Facts that shape the order:

- **A merge is not always a deploy.** Argo CD auto-syncs everything under `kubernetes/` except Cilium and Argo CD itself. A merge deploys app images and the Helm charts of `cert-manager`, `openebs`, `metrics-server`, `sealed-secrets`, the Intel GPU plugin and the cert approver. Nothing deploys on merge for: Cilium and the Argo CD chart (manual sync), Talos and Kubernetes (manual upgrade), Terraform (manual `task tf:apply`), mise tools, hooks and GitHub Actions.
- **The gate today is the `Lint` check** (render and schema check of every app with kubeconform, trivy, tflint, secrets, formatting). There is no staging cluster and no Terraform plan in CI yet, so the gate cannot see runtime or state changes.
- **How the merge happens.** Renovate waits for the checks of its PR and merges it through the API, a pull request merge. The ruleset on `main` requires the `task lint:all` check, so a red PR cannot merge. `allow_auto_merge` is `true`, which also allows GitHub's native auto-merge for your own PRs.
- **Rollback is a `git revert`** of the merge commit, then Argo CD syncs the previous state. Stateful apps keep their data in their config PVCs, which are not backed up yet (see VolSync), so take a manual backup in the app first until that exists.

Tasks, in order. Do not start a phase before the previous one ran cleanly for a few weeks.

- [ ] Phase 0, groundwork:
  - [ ] Notification when an automatic merge breaks something: Argo CD to Slack is done (see DONE). Still open: confirm the Actions failure mail covers a red `Lint` on `main`
  - [ ] Copy `~/homelab-backups/` off the laptop (it holds API keys, so encrypt it first, for example with age). Back up the other media apps too (Prowlarr, qBittorrent, Jellyfin have no backup yet)
- [ ] Phase 1 is live (rules in `renovate.json`, see DONE). Then wait a few weeks before phase 2:
  - [ ] Confirm the first automatic merge of each kind: GitHub Actions, hook tag, mise tool (first candidate: `cf` 1.4.0), tflint ruleset
  - [ ] Negative test: a PR with a red `Lint` must not be merged. A half-updated `mise.lock` (as in PR #4) is a realistic case, `Lint` should catch it
- [ ] Phase 2, deploys, small and stateless: `metrics-server`, `kubelet-serving-cert-approver`, the Intel GPU plugin (patch and minor). The rule is already in `renovate.json` with a 7 day release age and `automerge: false`: flip it to `true` when phase 1 has run cleanly for a few weeks, and take a manual backup first. Green `Lint` is the gate. After each merge check that the app is Synced and Healthy. Digest-only refreshes of the media images are not part of this phase (stateful, they belong to phase 4). Not exercised yet: all three add-ons are current, so no update has gone through the rule
- [ ] Phase 3, Claude review for the riskier updates (details below). Build it first in comment-only mode on every Renovate PR, read a few weeks of verdicts, and compare them with what you would have decided
- [ ] Phase 4, deploys with state or secrets, patch only, after Claude returns high confidence: Sonarr, Radarr, Prowlarr, qBittorrent, Jellyfin, Configarr (stable lines only, never a pre-release such as Sonarr v5 or Radarr 7.1.1), `cert-manager`, `sealed-secrets`, `openebs`. Minor versions stay manual until the patch flow has been quiet for a few months
- [ ] Phase 5, Terraform providers (patch, then minor): only after the Terraform CI posts a plan and the plan is empty. Merging changes no infrastructure, but a provider bump can change what the next apply does, so the empty plan is the gate. Major versions stay manual (azurerm v5 needed a code change)
- [ ] Never automatic: Cilium, the Argo CD chart, Talos, Kubernetes, anything with a major version, pre-release lines, and the `terraform/github` and `terraform/azure` stacks when a plan shows a change

#### Claude review of a Renovate PR (summary and confidence level)

Goal: a PR comment that summarizes what changed (release notes, breaking changes, migrations, what is relevant to our config) and gives a confidence level (high, medium, low) with its reasons. Automatic merge needs high. The review can only add a requirement, it never replaces `Lint`.

- [ ] Read the verdicts of a few more Renovate PRs and compare them with your own judgment (first runs: #21 HIGH, #22 LOW, #6 MEDIUM, all plausible). Set a monthly spend limit on the workspace `homelab-ci` in the Console (user action)
- [ ] Least privilege, follow up: the rule `Bash(gh api repos/*)` matches only the start of the command, so flags such as `-X POST` are not blocked by the pattern (the hostile test showed Claude refusing, not the rule). Tighten (drop `gh api`, or deny `-X` and `--method`, test the patterns first) before the verdict becomes a required check or the token gets more rights
- [ ] Verdict as a check: the job parses the confidence from Claude's reply and fails unless it is `high`, so a red check stops Renovate from merging. Validate the parsing on a few real PRs, including a hostile release note, before trusting it
- [ ] Cost check: measured $0.075 to $0.11 per run on 5 runs (6 to 14 turns, under a minute). Still to do: compare with the Console usage page, then enable for all Renovate PRs as it already is, and decide whether Haiku 5.5 is worth testing (not urgent at this cost)
- [ ] Decide the model on measured results: Sonnet 5.5 first, try Haiku 5.5 (about 20 times cheaper per token) and keep it if the verdicts match

**Cost of the Claude review (estimates, not measured yet).**

- **GitHub Actions minutes:** the action runs on a GitHub-hosted runner. Standard runners are free for public repositories, check GitHub's billing page to confirm for this account. The lint workflow already runs for about 1 minute.
- **API tokens, paid per token** (prices of 2026-11-03 per million tokens, input and output: Sonnet 5.5 $2 and $10, cached input $0.10, Haiku 5.5 $0.10 and $0.50, Opus 5.5 $4 and $20). A review of one Renovate PR is a small diff plus release notes. Assumption: 5 to 15 turns, 100K to 300K input tokens in total (mostly cache reads after the first turn), 5K to 10K output tokens. That gives roughly $0.10 to $0.40 per review on Sonnet 5.5 and $0.01 to $0.03 on Haiku 5.5.
- **Volume:** only phase 3 and later PRs are reviewed, for example 5 to 20 a month. That is about $0.50 to $8 a month on Sonnet 5.5, and under $1 on Haiku 5.5. A bad prompt or a runaway loop is the real risk, hence `--max-turns`, the timeout and the spend limit.
- **With a Claude subscription token instead:** no per-token bill, but the runs use the plan's usage and can slow interactive sessions. Not recommended for shared automation.

## 5. Repository, CI and Terraform

- [ ] CI for Terraform, plan only (workflow `.github/workflows/terraform.yml`, uses the plan OIDC identity). The lint part exists in `.github/workflows/lint.yml`, so this workflow only adds the plans:
  - Pull requests: `plan` with the plan identity for `cloudflare`, `landing` and `azure`, one comment per directory. `github` is not planned in CI (it needs a GitHub token with admin rights).
  - No apply in GitHub CI, for any directory. Every apply is run locally with `task tf:apply`, after reading the plan in the pull request. The reasons: `azure` holds the identities, the role assignments and the state account, so an identity able to apply it could grant itself more rights, and `github` holds the ruleset and the environment that guard CI.
  - Reuse the steps of `lint.yml` (checkout without credentials, `jdx/mise-action`, actions pinned by SHA). Add `.github/zizmor.yml` if a rule needs an exception.
  - Needs: the sops age key and the Cloudflare token as repository secrets (read only plan scope for Cloudflare), the plan identity client ID and the tenant and subscription IDs as repository variables (outputs of the `azure` stack), `concurrency` per directory, no `continue-on-error`.
- [ ] Decide what to do with the apply identity (`homelab Terraform apply`) and the `production` environment, unused while CI never applies. Remove them from the `azure` and `github` stacks, or keep them for a future apply job. The `production` environment has no required reviewer
- [ ] Evaluate an `anthropic` Terraform stack for the Claude Console side of the review workflow (workspace `homelab-ci`, service account, federation issuer and rule, today created by hand in the Console). Check first: the provider on the Terraform Registry (maturity, version, which resources are stable), the credential (`ant auth login --profile admin --scope org:admin` locally, no org:admin rule in CI), importing the existing resources, a new state key `anthropic.tfstate` in the Azure backend, `deletion_protection` behaviour, and whether the state would hold anything sensitive (federation resources should not). Decide: keep it in the Console or move it to code. Not urgent, the Console setup works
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
