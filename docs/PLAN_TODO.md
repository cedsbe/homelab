# Plan: to do

Status on 2026-12-23: one node (`m70q`, Talos v1.14.8, Kubernetes v1.37.1), all 17 Argo CD apps Synced and Healthy. Finished work is in [PLAN_DONE.md](PLAN_DONE.md).

**Rule:** when a task is finished, move it from this file to [PLAN_DONE.md](PLAN_DONE.md) in the same commit, with the date. Keep this file to open work only.

## Next up

1. Test one movie end to end in Radarr, then the other media checks (section 2).
2. Network policies for `kube-system` (last, Cilium and CoreDNS live there), then the Talos firewall (section 1).
3. Talos and Kubernetes upgrade, PRs #20 and #19, after Talos 1.15.1 is out (section 4).

## 1. Network and cluster policies

Review, findings and proposals are in [policies.md](policies.md) (survey of 2026-12-18, nothing implemented or tested yet). Order:

- [ ] Quick wins:
  - [ ] Memory limits: all live (2026-12-23). Still to do: `kubectl top` after a week (around 2026-12-30) to adjust the limits of Argo CD, Cilium, Hubble and the media quota. Not covered: the Hubble certificate generation job (the chart has no key for it, it runs for seconds)
- [ ] Network policies for the other namespaces: `intel-gpu-plugin`, `openebs`, `kubelet-serving-cert-approver`, `cert-manager` and `argocd` are done (see DONE). Still to do: `kube-system` last
- [ ] `ValidatingAdmissionPolicy` for the conventions in AGENTS.md: `pod-baseline` and `homelab-conventions` are live on `Warn` and `Audit` (see DONE), `task test:pod-policy` passes. Still to do:
  - [ ] Fix what the real workloads trigger: the Argo CD components have no memory limit (the memory limits quick win, in a PR). Then move `homelab-conventions` to `Deny`
  - [ ] Move `pod-baseline` to `Deny` (the namespace labels stay as the second line), after a few days without a surprise
  - [ ] Policies for the workload kinds (Deployment, StatefulSet, CronJob), so a bad manifest fails at `kubectl apply` or at the Argo CD sync and not later as a ReplicaSet event
- [ ] Argo CD projects `infra` and `apps`, lock the `default` project
- [ ] Talos ingress firewall (last, lockout risk)
- [ ] Stricter Kubernetes policy checks in the hooks: kube-linter or Kyverno rules for the repo conventions (drop ALL, memory limits, `runAsNonRoot`). Trivy skips LOW findings (CPU limits, uid below 10000) on purpose
- [ ] Dependency vulnerability scanning: trivy filesystem scan or OSV-Scanner (the hooks only check misconfigurations and secrets)

## 2. Media

Plan, numbers and open decisions: [media-quality.md](media-quality.md).

- [ ] Test one movie end to end in Radarr (search, download, import, Jellyfin refresh). Sonarr is tested end to end. Jellyfin playback is tested (2026-12-25). Waiting for a movie to download, that also gives the first real import and hardlink after the NFS change and the network policies.
- [ ] Confirm the TorrentLeech seed rule, and maybe add a seed time backstop (the ratio of 2 is set in Prowlarr and qBittorrent, not in Git)
- [ ] Confirm the TV size caps (assumed 15, 20 and 30 MB/min for WEB-1080p, 10, 12 and 20 for WEB-720p)
- [ ] Confirm that an incoming peer connection reaches qBittorrent from the internet on port 6881 (the forward on the UDR7 exists, the Service answers on the LAN)
- [ ] Jellyfin: tick hardware decoding for HEVC in the playback settings (done in the UI, not in Git)
- [ ] Radarr: PR #6 (7.1.1, pre-release) is on hold. Wait for the stable 7.1.2.11103 image on `ghcr.io/home-operations/radarr`, merge the new Renovate PR after a Radarr backup, then close #6

## 3. Remote access and DNS

- [ ] Optional: DNSSEC for `ghiot.be`, `ghiot.ca`, `ghiot.net` and `hlbear.xyz` (Cloudflare signs, then the DS record goes to each registrar, OVH for `ghiot.be`)
- [ ] Argo CD webhook from GitHub through a Cloudflare Tunnel (`cloudflared` alone, no Caddy, no dedicated Gateway). Today Argo CD polls Git every 3 minutes, the webhook makes a push refresh the apps in seconds. It only speeds up the refresh: Cilium and Argo CD stay manual sync. Cheaper fallback if this is dropped: `timeout.reconciliation: 60s` in `argocd-cm`. Details below.

### Argo CD webhook from GitHub (plan, nothing done yet)

Path of a request: GitHub, then the Cloudflare edge (proxied hostname), then the tunnel, then `cloudflared` in the cluster, then `argocd-server` port 8080 (the Service port 80 maps there). The tunnel is outbound only, so no router port forward and the home IP stays hidden. Why not Caddy: `cloudflared` filters by path itself, Cloudflare gives WAF and rate limiting, Caddy would add a pod, a policy and a config for no new capability. Why not a Gateway: the tunnel goes straight to a Service, a Gateway would need a LoadBalancer IP and a port forward, which is what the tunnel avoids.

**Security model.** The webhook endpoint (`/api/webhook`) only triggers a refresh of apps that use the pushed repository, and Argo CD rejects a payload whose HMAC signature does not match the shared secret. The real risk is not the endpoint, it is that `argocd-server` (the whole API and UI) sits behind a public hostname. Three layers keep the rest unreachable: the tunnel ingress rule (path `^/api/webhook$` only, everything else `http_status:404`), the network policy (`cloudflared` can only reach `argocd-server:8080` and Cloudflare), and Argo CD itself (`anonymous` is off, an unauthenticated API call returns 401).

**Steps, in this order** (each one is its own PR or manual step, each one can be undone alone, and polling keeps working the whole time, the webhook only adds):

1. **Decisions first** (see "To decide" below), then the token: the Cloudflare API token used by `terraform/cloudflare` needs the account permission "Cloudflare Tunnel: Edit" and the zone permission "Zone WAF: Edit" (owner, in the dashboard), and the account id as a variable.
2. **Terraform, `terraform/cloudflare/`** (PR, then the owner runs `task tf:apply` after reading the plan): a tunnel, its configuration (one ingress rule for the webhook hostname to `http://argocd-server.argocd.svc.cluster.local:80` limited to the path `^/api/webhook$`, then a catch-all `http_status:404`), a proxied CNAME for the hostname to `<tunnel id>.cfargotunnel.com` (through `records_public` in the tfvars), and a WAF custom rule (`cloudflare_ruleset`, phase `http_request_firewall_custom`) that blocks every request to the hostname unless it is a `POST` from one of GitHub's hook addresses. The addresses come from the `hooks` list of `https://api.github.com/meta`, read by a Terraform `http` data source, so a change on GitHub's side shows up as a plan diff instead of a silent break. Check: `terraform plan` shows only those resources, and the rule expression fits the rule size limit (the `hooks` list has IPv4 and IPv6 ranges, check the length before applying).
3. **Tunnel token into the cluster** (owner): read the token from the Terraform output (sensitive) and run `task seal:value NAME=cloudflared-token NAMESPACE=cloudflared KEY=token OUT=<file>`. Never paste it in chat.
4. **Namespace and app** (PR): `cloudflared` namespace in `kubernetes/infra/system/namespaces/` with PodSecurity `restricted` enforce, warn and audit. `kubernetes/infra/network/cloudflared/` (`app.yaml` with `namespace: cloudflared` and `autoSync: true`, plain manifests, no Helm chart): Deployment with 1 replica, image pinned by tag and digest, `tunnel --no-autoupdate run` with `TUNNEL_TOKEN` from the SealedSecret, `runAsNonRoot`, read-only root filesystem, capabilities dropped, seccomp `RuntimeDefault`, `TZ`, memory request and limit (set from `kubectl top` after a week), readiness probe on the `cloudflared` metrics `/ready` endpoint, no ServiceAccount token. Add the new Renovate rule check (image is not in the auto-merge list, it is a network-facing component).
5. **Network policies** (same PR or the next one, audit mode first as for the other namespaces): `cloudflared`: ingress none, egress DNS, Cloudflare's edge on 7844 (TCP and UDP, the internet except private ranges), and `argocd-server` on 8080 only. In the Argo CD chart (`templates/network-policy.yaml`), add `cloudflared` pods in the `cloudflared` namespace to the ingress of `argocd-server` on 8080. This one changes the Argo CD chart, so it is a manual sync: look at the diff first.
6. **Argo CD webhook secret** (PR, manual sync). Checked in the Argo CD 3.6.7 source (`util/settings/settings.go`): the GitHub webhook secret is read only from the key `webhook.github.secret` of `argocd-secret`, there is no `$secret:key` indirection for it. And without a secret configured, Argo CD accepts unsigned payloads, so this step must be live and tested before the GitHub webhook exists. `argocd-secret` is created by the chart, so the secret has to be added to it without a plaintext value in Git. Suggested way: a `SealedSecret` named `argocd-secret` with the Sealed Secrets patch behaviour (`sealedsecrets.bitnami.com/patch: "true"`, available since v0.23.0, the controller here is v0.41.2), which adds or updates only the `webhook.github.secret` key and leaves `admin.password` and `server.secretkey` alone. Test it first on a throwaway Secret in `policy-test` (the patch annotation goes on the Secret or on the SealedSecret template, the README says "annotate your Secret", confirm which). Argo CD applies the chart with server-side apply, so a key owned by another manager should not show as drift, check that the app stays Synced. Fallback if the patch does not work: `configs.secret.createSecret: false` plus one SealedSecret holding every key of `argocd-secret`, that one is risky (it resets the admin password hash and the signing key).
7. **Test before GitHub exists** (from outside the LAN, for example a phone on mobile data): `/` and `/api/version` on the public hostname must return 404, `GET /api/webhook` and a `POST` with no or a wrong signature must be refused and must not refresh anything. Then in Hubble: `cloudflared` talks only to `argocd-server` 8080 and the Cloudflare edge, no dropped flow. If any of the 404 checks returns 200, stop and remove the DNS record.
8. **GitHub webhook** on `cedsbe/homelab`, in Terraform (`github_repository_webhook` next to `github_repository.homelab` in `terraform/github/main.tf`): payload URL `https://<hostname>/api/webhook`, content type `json`, event `push` only, SSL verification on. The secret is a `random_password` in the same stack, so nobody types or sees it: `terraform output` (sensitive) gives it once to the owner, who feeds it to `task seal:value` for step 6. Order: step 6 live first, then this apply.
9. **Verify**: "Recent deliveries" in GitHub shows a `200` for the ping, then push a trivial commit and check that the app refreshes within seconds (the app's `reconciledAt` and the repo-server log), not after up to 3 minutes. Confirm a push to another branch does nothing harmful.
10. **Docs and DONE**: entry in `PLAN_DONE.md` with the date, the section in `policies.md`, and a short runbook note: rotate the secret, rotate the tunnel token, and the emergency off switch (delete the DNS record, or scale `cloudflared` to 0, or disable the webhook in GitHub).

**Rollback at any step:** delete the proxied DNS record (the tunnel is then unreachable), or `kubectl -n cloudflared scale deploy cloudflared --replicas=0`. Polling is unchanged, so nothing depends on the webhook.

**Decided (2026-12-29):** the public hostname is `hook.ghiot.ca`, the tunnel is in Terraform, the GitHub webhook is in Terraform, and a WAF rule filters on GitHub's addresses.

**To decide:**

- Several services behind `hook.ghiot.ca` (the owner wants to reuse it). `cloudflared` ingress rules can match a path but cannot rewrite it, so `/argo/api/webhook` would reach Argo CD as `/argo/api/webhook` and fail. A Cloudflare Transform Rule can rewrite the path at the edge, but then `cloudflared` sees the same `/api/webhook` for every service and cannot tell them apart. So either (a) one hostname per service, all in the same tunnel and each with its own rule, for example `hook-argocd.ghiot.ca` (one level under `ghiot.ca`, the free Universal certificate does not cover `argocd.hook.ghiot.ca`), or (b) a small reverse proxy behind `cloudflared` (Caddy, `handle_path /argo/*`) that strips the prefix and routes. Recommendation: (a) now, (b) only when a second service really needs to share the hostname.
- The webhook secret flow in step 8 and step 6 above (suggested, not yet agreed): generated in Terraform, kept in the Azure state (private backend, the tunnel secret lands there too), copied once by the owner into `task seal:value`. Rotation is `terraform taint` on the `random_password`, apply, re-seal, sync.

**Not validated (nothing was run):** the Terraform resource names for the tunnel in provider 5.30.0 and the token permission needed, that Cloudflare's bot protection or managed rules let GitHub's delivery through, that the Sealed Secrets patch behaviour adds the key to `argocd-secret` and the app stays Synced, that the WAF rule fits the size limit with the full `hooks` list, and that the `argocd-server` policy rule is enough for `cloudflared` (it connects to the Service, which resolves to the pod on 8080).

## 4. Updates

Renovate opens the PRs. Only the phase 1 allowlist (see below and `renovate.json`) auto-merges, everything else is merged by hand.

- [ ] Talos and Kubernetes (decision 2026-12-25: wait for Talos 1.15.1, then Talos first and Kubernetes after, bump topf to 0.7.0 before, take backups first): PR #20 (Talos 1.15.0, touches `topf.yaml`, `Taskfile.yml`, `.mise.toml` and `mise.lock`) and PR #19 (Kubernetes 1.38.0, `topf.yaml`). Both are minor jumps from 1.14.8 and 1.37.1. Check which Kubernetes versions Talos 1.15 supports, read the release notes, then upgrade by hand with `task talos:upgrade` (it takes an etcd snapshot first). Merge the PRs only when the node runs the new version, `talosctl` stays in step with the node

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

Tailscale subnet router advertising only the Gateway /32 (dropped for now by the owner on 2026-12-25, needs a Tailscale key), Kargo, Argo Rollouts, Tetragon, Crossplane, OpenTelemetry, Pocket ID SSO for Argo CD, Kyverno, vCluster, KEDA, a Go operator, Immich, Paperless-ngx, Homepage, Gatus.
