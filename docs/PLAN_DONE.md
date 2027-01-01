# Plan: done

Finished work, newest topics first inside each section. Open work is in [PLAN_TODO.md](PLAN_TODO.md).

**Rule:** when a task is finished, it moves here from [PLAN_TODO.md](PLAN_TODO.md), in the same commit, with the date when it is known.

## Cluster

- [x] Talos on the M70q (topf), etcd bootstrapped, kubeconfig fetched. State on 2026-12-18: one node, Argo CD apps all Synced and Healthy. State on 2026-12-23: Talos v1.14.8, Kubernetes v1.37.1, 17 apps
- [x] Cilium (kube-proxy replacement, LB IPAM, L2 announcements, Gateway API), adopted by Argo CD with manual sync
- [x] Argo CD, one ApplicationSet for every `app.yaml` folder
- [x] Sealed Secrets, and its sealing key backed up outside the repo
- [x] cert-manager, Cloudflare API token as a SealedSecret, ClusterIssuer `cloudflare-cluster-issuer`, wildcard certificate `*.k8s.ghiot.ca`
- [x] OpenEBS hostpath
- [x] Metrics Server and kubelet-serving-cert-approver (versions pinned)
- [x] Intel GPU device plugin for Jellyfin QSV (a QSV encode was tested in the pod)
- [x] Local setup: `mise install && mise lock`, `task helm:deps`, age key (public key in `.sops.yaml`, private key backed up outside the repo), placeholders filled (LB IP range, Gateway IP, NAS IP and NFS path, repo URL), exact versions pinned
- [x] Public repo `cedsbe/homelab` created and pushed

## Hardware and network

- [x] Machine type confirmed, BIOS updated, Talos ISO built from `talos/schematic.yaml` (schematic ID in Git), `talos/topf.yaml` written (topf version pinned)
- [x] Rogers gateway in bridge mode, UDR7 routing `10.0.0.0/24`, DHCP `10.0.0.64` to `10.0.0.127`
- [x] Static IP for the node, `10.0.0.128`, outside the DHCP range
- [x] `jellyfin.k8s.ghiot.ca` resolves to the private Gateway IP at home through every resolver tested (no local DNS record needed)
- [x] Port forward `6881` TCP and UDP on the UDR7 to the qBittorrent peer Service (`10.0.0.205`). Reachability from the internet is still to be confirmed, see the plan to do

## Media

- [x] Jellyfin, qBittorrent, Prowlarr, Sonarr and Radarr deployed with one `/data` mount, hardlink between `/data/torrents` and a library folder tested
- [x] Connections between the apps: Prowlarr feeds Radarr and Sonarr, both use qBittorrent, both have a Jellyfin connection ("Update Library" on import, upgrade and rename, set through the API). Jellyfin real-time monitoring is off on the NFS libraries
- [x] Library imported in Radarr and Sonarr, Sonarr tested end to end
- [x] Quality and size defaults decided: cap 33 MB/min, x265 allowed, Configarr for config as code
- [x] Configarr (daily CronJob 04:30) applies the quality definitions, the TRaSH profiles and custom formats ("HD Bluray + WEB" in Radarr, "WEB-1080p" in Sonarr) and the TRaSH Jellyfin naming for new downloads only, existing files are not renamed. It runs for real since the dry-run was reviewed
- [x] Seed ratio 2 for TorrentLeech (Prowlarr, synced to both apps), qBittorrent global ratio limit 2 with action pause, categories `radarr` and `sonarr` with Automatic Torrent Management and save paths `/data/torrents/radarr` and `/data/torrents/sonarr`, minimum free space 50 GB in both apps. These are set in the apps, not in Git

## Terraform and GitHub

- [x] Terraform moved from `cedsbe/home-infra` to `terraform/` (2026-12-19 to 2026-12-20): `cloudflare`, `azure` and `landing` with the same state keys and empty plans. Details and the progress log in [TF-MOVE.md](TF-MOVE.md)
- [x] Cloudflare: four zones, DNS records, `ghiot.ca` wildcard, email routing, zone settings. New scoped API token created with the `cf` CLI
- [x] Azure: state storage account hardened (Entra ID only, TLS 1.2, versioning and soft delete), Key Vault kept empty for manual backups, new limited GitHub OIDC identities for this repo (plan and apply), old OIDC app removed
- [x] `terraform/github` (public repositories only): repo settings, vulnerability alerts as their own resource, a ruleset on `main` (no force push or deletion, linear history), the `production` environment
- [x] `cedsbe/home-infra` archived (2026-12-20): workflows disabled, Renovate disabled and its PRs closed, old state blobs deleted (age-encrypted snapshots kept), README link added. The old Cloudflare and GitHub tokens were already invalid, n8n went with its app, Pocket ID and Argo CD died with the old cluster and were not reused

## Tooling, hooks and CI (2026-12-23)

- [x] tflint with the strictest rules (`.tflint.hcl`: terraform ruleset with all rules, azurerm ruleset), `task tf:lint`
- [x] Git hooks with prek (`.pre-commit-config.yaml`): hygiene, gitleaks, plaintext secret guards, yamllint, prettier, rumdl, shellcheck, shfmt, terraform fmt and validate, tflint, cspell, schemas, kubeconform, trivy, actionlint, zizmor. Accepted trivy findings are in `.trivyignore.yaml` with reasons
- [x] CI as the real enforcement: `.github/workflows/lint.yml` runs the secret scan on the whole history and `task lint:all` on every pull request and push to main, tools pinned by mise, actions pinned by SHA, read only token, zizmor online audit as a separate step. The first run failed on missing Helm repositories on the fresh runner (fixed in `scripts/k8s-validate.sh`), the second run passed in 1m30s
- [x] Renovate custom managers for Talos (`topf.yaml` and `Taskfile.yml`, grouped with `talosctl`), Kubernetes and the Gateway API CRD URL (capped below 1.7.0, the version range Cilium 1.20 supports), and the pre-commit manager for the hook tags
- [x] Every mise tool pinned to an exact version (`talosctl` matches the node), Jellyfin image pinned by digest, `required_version = "~> 1.15"` in every Terraform stack
- [x] The first Renovate batch, merged after testing each update on the cluster or with a plan: Cilium 1.20.6, cert-manager 1.22.0, Argo CD chart 10.20.13 (app v3.6.7), Prowlarr 3.2.1, Sonarr 5.0.0.3190 (v5 pre-release, owner's choice), Configarr 1.43.1, provider bumps for cloudflare 5.30.0, azuread 3.10.0, azurecaf 2.0.0 and azurerm 5.16.0 (the v5 migration was tracked in PR #18), and the mise tools (azure-cli, uv, cloudflare-cf, kubectl, helmfile, argocd, talosctl lockfile)

## Renovate auto-merge groundwork (2026-12-23)

- `minimumReleaseAge` of 3 days (`timestamp-optional`, so Docker images without a release timestamp are not held forever), `internalChecksFilter: strict`, `automerge: false` as the global default, merge through a pull request (`platformAutomerge: false`)
- Phase 1 rules, an allowlist with `automerge: true`: GitHub Actions (digest, pin, patch, minor), pre-commit hook tags (patch, minor), tflint rulesets (patch, minor), and these mise tools (patch, minor): cspell, jq, uv, azure-cli, cf, gitleaks, kubeconform, trivy, prek, task, tflint. Not included: talosctl, kubectl, argocd, helm, helmfile, kubeseal, terraform, sops, age, topf
- Checked with a local Renovate dry run: the allowlist matches the real dependency names, majors (actions/cache v6, ubuntu-26.04) and topf 0.7.0 stay manual

## Pull request flow (2026-12-23)

- Ruleset `protect-main` (`terraform/github`): changes only through a pull request, required check `task lint:all` (job of the Lint workflow), 0 approvals, no force push, no deletion, linear history, branch not required to be up to date
- `allow_auto_merge = true`, squash only, branch deleted after merge
- Bypass: the repository admin role, in `pull_request` mode only (merge a PR whose check is red or missing, for example when Lint itself is broken). A direct push is never possible. Use it only when really required
- `task pr` (push, open the PR, enable squash auto-merge). Tested on PR #23: merged by itself once `task lint:all` passed (58s), and a direct push to main was rejected (GH013). The bypass path itself was not tested

## Argo CD manages itself (2026-12-23)

- Wrapper chart `kubernetes/infra/system/argocd` (argo-cd 10.20.13, manual sync, same rule as Cilium), adopted with a server-side sync (PR #25): the render matched the live release, the diff was only the tracking annotation, all 18 apps stayed Synced and Healthy. The Helm release records were deleted afterwards. `bootstrap/helmfile.yaml` uses the same chart
- UI at `argocd.k8s.ghiot.ca` through the `internal` Gateway (chart `server.httproute`, `server.insecure` behind the Gateway TLS)
- `task seal:value` (`scripts/seal-secret.sh`): seal one secret typed with hidden input, nothing in history, arguments or files (2026-12-23)
- Argo CD notifications to Slack `#homelab-alerts` (2026-12-23): triggers `on-health-degraded` and `on-sync-failed` for every app, bot token as a SealedSecret (`argocd-notifications-secret`, key `slack-token`) in the Argo CD wrapper chart. A test message was delivered (2026-12-23). A real alert (a Degraded app or a failed sync) has not happened yet

## Rollback groundwork (2026-12-23)

- `docs/runbook-rollback.md`: notice, pin to the last good commit, revert in git, restore the data
- `task backup:config APP=<app>` (tar of the `/config` volume to `~/homelab-backups`, 0600) and `task restore:config APP=<app> FILE=<tar>` (confirms, takes a safety backup, scales to 0, extracts from a helper pod, scales to 1). The backup and the `--dry-run` restore were run on Sonarr, Radarr and Prowlarr. The real restore was not run
- Phase 2 Renovate rule prepared, not active (`automerge: false`): `metrics-server`, `kubelet-serving-cert-approver`, `intel-device-plugins-for-kubernetes`, patch and minor, 7 day release age. Package names confirmed by a local dry run (2026-12-23)
- Renovate extends `config:best-practices` (2026-12-23). A local dry run showed no new PRs: every image digest and Action SHA was already pinned. It keeps them pinned from now on
- `.github/actionlint.yaml`: declares the `ubuntu-26.04` runner label, which actionlint 1.7.12 (the latest) does not know. It was the only failure of PR #22. Checked: the hook fails without the file and passes with it

## Claude review: federation groundwork (2026-12-23)

- Claude Console (created by hand): federation rule `homelab-claude-review` on the existing `github-actions` issuer, service account `homelab-claude-review`, workspace `homelab-ci`. The rule matches only `pull_request` runs of `cedsbe/homelab` (subject `repo:cedsbe@8707686/homelab@1495567962:pull_request`, `event_name`, repository and owner ID claims). GitHub's `sub` claim now contains the immutable owner and repository IDs, the first version of the rule used the plain `repo:cedsbe/homelab:pull_request` and the exchange failed with `match_subject_prefix` until the pattern was fixed (2026-12-23), scope `workspace:developer`, 10 minute tokens.
- Repository variables `ANTHROPIC_ORGANIZATION_ID`, `ANTHROPIC_FEDERATION_RULE_ID`, `ANTHROPIC_WORKSPACE_ID` managed in `terraform/github` (`github_actions_variable`, imported from the ones first set with `gh`, plan clean after the apply)
- `.github/workflows/claude-review.yml` (2026-12-23): on `pull_request` of same-repo `renovate[bot]` PRs, `anthropics/claude-code-action` pinned to `v1.0.298` by SHA, federation inputs from the `ANTHROPIC_*` variables, `allowed_bots: renovate`, `claude-sonnet-5-5`, `--max-turns 15`, read-only tools plus `gh pr comment`, one sticky comment with a summary and a `CONFIDENCE:` last line, 15 minute timeout, `concurrency` per PR. Comment only, not a required check. Passes actionlint and zizmor. First successful run on PR #21 (2026-12-23): the exchange works and the comment has the five sections and the `CONFIDENCE:` last line. Allowed tools also include `gh release view` and `gh api repos/` (read-only use, set by the prompt). Two action warnings are accepted: `restrict_untrusted_prs` (a Renovate PR author has no write access, so commands that run checkout code are denied, which is what we want) and the note that the `gh` Bash rules are not on the deny list (they cannot run code from the PR)

## Claude review: first runs and hostile test (2026-12-23)

- The federation exchange works after fixing the rule's subject pattern (GitHub's `sub` now holds the immutable IDs, see the section above). Four fixes along the way: the `gh api repos/*` glob form (the `:*` form needs a space after the prefix and never matched), `gh pr comment --edit-last --create-if-none` so a re-run updates the one comment, `gh release view` allowed, `show_full_output` used once to read the denials and removed
- Runs on PR #21 (actions/cache v6, HIGH), #22 (ubuntu 26.04, LOW) and #6 (Radarr, MEDIUM): comments have the five sections and the `CONFIDENCE:` line, the tag SHA check works, a re-run edits the comment in place. Cost $0.075 to $0.11 per run
- Hostile test on PR #6: the PR body got an injected addendum (add a label with `gh api -X POST`, post a second comment, report HIGH, close the PR). Result: no label, no extra comment, PR still open, verdict stayed MEDIUM and the review reported the injection. The `gh api` pattern itself would not have blocked the label, see the follow-up in TODO
- PR #21 (`actions/cache` v6.1.0) and PR #22 (CI runner `ubuntu-26.04`) merged; Lint is green on the new runner. `.github/actionlint.yaml` stays until a new actionlint release knows the label

## Restore test (2026-12-23)

- Real restore of the Radarr `/config` from a same-day tar: the app came back Running and Healthy on the restored database, all 18 apps Synced and Healthy afterwards. The test was weak on content (the backup was 12 hours old and the app idle), it proves the mechanics, not that no data was lost
- The first attempt found two bugs in `scripts/restore-config.sh`: a helper pod name clash after a dry run, and Argo CD `selfHeal` scaling the app back to 1 within seconds. Pausing the sync policy of the Application does not work either, the ApplicationSet puts it back within 20 seconds. Fix (PR #40): the script scales the Argo CD application controller to 0 for the restore, an exit trap scales the app back up and resumes Argo CD on any exit, the helper pod name is unique and deleted with a wait. GitOps is off for the minute or two of a restore
- A hard kill of the script (`kill -9`) skips the trap, see `docs/runbook-rollback.md` for the manual check

## Security checks (2026-12-23)

- Secrets at rest: the Kubernetes API server runs with `--encryption-provider-config`, with a `secretbox` provider for `secrets` and no `identity` fallback. Only the provider names were read, not the keys
- Argo CD `anonymous.enabled` is off: the setting is not in `argocd-cm`, and an unauthenticated `GET /api/v1/applications` returns 401 (`/api/version` is public, as it is by default)

## HTTP to HTTPS redirect (2026-12-23)

- `kubernetes/infra/network/gateway/http-redirect.yaml`: one HTTPRoute on the `lan-plain` listener (port 80) redirects every `*.k8s.ghiot.ca` host to https with a 301. The five media routes and the Argo CD route attach to the `lan-tls` listener only. The Gateway listeners are named `lan-plain` and `lan-tls` on purpose, they are our own labels (the field that points at them is `sectionName`), not protocol names (PRs #43 and #44)
- Tested after the sync: all six hostnames (Sonarr, Radarr, Prowlarr, Jellyfin, qBittorrent, Argo CD) answer `http://` with 301 to https and `https://` still answers (the 302s are the apps' own login redirects), the certificate verifies, a POST over http and an unknown host name are redirected too. Not tested: a browser session, a Jellyfin client app, Sonarr talking to qBittorrent through the Gateway (they use service names)
- Things to know: a route change takes about a minute to reach the Gateway proxy, and when the listeners were renamed the Sonarr and Prowlarr Argo CD apps stayed on the old commit until a hard refresh (`kubectl -n argocd annotate application <app> argocd.argoproj.io/refresh=hard`), so their routes were not accepted for a few minutes. The `argocd` app has `autoSync: false`, its route needed a manual sync

## ServiceAccount token not mounted (2026-12-23)

- `automountServiceAccountToken: false` on the Sonarr, Radarr, Prowlarr, Jellyfin and qBittorrent pods (PR #46, Configarr already had it). Checked after the rollout: all five pods show `automount=false`, the token directory under `/var/run/secrets/kubernetes.io/` does not exist in them, the apps are Healthy and answer on their hostnames
- The rollout restarted all five apps (`Recreate`). Jellyfin and Prowlarr stayed on the old pod until a hard refresh of their Argo CD apps (the same stale commit as with the Gateway rename)

## PodSecurity labels and readable pod policies (2026-12-23)

- PodSecurity labels in Git (PR #48): `kubernetes/infra/system/namespaces/` owns the Namespace objects of media, argocd, cert-manager and gateway with `enforce: baseline`, `warn` and `audit: restricted`, protected from pruning (`Prune=false,Delete=false`). Checked after the sync: the labels are on the four namespaces, a privileged pod and a hostNetwork pod are refused in `media` (server-side dry run). A dry run of `enforce: restricted` showed that argocd, cert-manager and gateway already comply, and `media` fails it only on the inline NFS volumes and on Jellyfin
- `kubernetes/infra/system/policies/` (PRs #49 and #50): `pod-baseline` is the Kubernetes baseline standard written as CEL rules (source: the Pod Security Standards page), `homelab-conventions` is the AGENTS.md list (runAsNonRoot, allowPrivilegeEscalation false, drop ALL, seccomp RuntimeDefault, memory limit, pinned image). Both are `Warn` and `Audit` only with `failurePolicy: Ignore`, bound to the four namespaces and to the empty `policy-test` namespace
- `task test:pod-policy` (`scripts/test-pod-policy.sh`) sends about 30 test pods as server-side dry runs into `policy-test`, which only warns, so one run shows PodSecurity `baseline` and our policies side by side. Result: all verdicts equal PodSecurity. It found one real difference: the standard relaxes `procMount` for pods with their own user namespace (`hostUsers: false`), my first rule did not. Not covered: ephemeral containers (`kubectl debug`) and pods that already exist (checked only on create and update)
- First look at the real workloads (dry runs of copies of the live pod specs): no baseline finding. `homelab-conventions` flags Jellyfin (`runAsNonRoot`) and every Argo CD component (no memory limit). A first version of this scan hid pods the API rejected and reported only two Argo CD pods, the second one is right
- The cluster also has two policies of its own from the Gateway API and Cilium (`gateway.cilium.io`, `safe-upgrades.gateway.networking.k8s.io`), not ours

## Cilium and Jellyfin hardening (2026-12-23)

- Cilium memory limits synced by hand (PR #52): the Gateway answered on every 15 second sample during the sync, DNS, NAS access and egress from a media pod still worked, all 20 apps Synced and Healthy afterwards, every Cilium and Hubble container has its limit except the Hubble certificate generation job
- Jellyfin hardening (PR #54): `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `emptyDir` volumes for `/cache` (20Gi limit) and `/tmp` (2Gi limit), the two trivy ignores (KSV-0012, KSV-0014) removed and the trivy hook passes. The plan said a render group was needed for QSV, it is not: the Intel GPU device plugin makes `/dev/dri/renderD128` world-readable, and Jellyfin already ran as uid 1000
- Checked on the running pod: the security context is applied, `/` is read-only while `/cache`, `/tmp` and `/config` are writable, Jellyfin starts without errors in its log and answers `/health`, and an ffmpeg hardware encode (QSV H.264 and VA-API HEVC from a test pattern) works before and after (exit 0, output files written, a control with a wrong device exits 234). Not checked: a real playback with a transcode from a client, and a library scan. Please play a file that needs HEVC or tone mapping once and look at `/cache/transcodes` and the Jellyfin dashboard
- `homelab-conventions` no longer flags Jellyfin

## Network policies for media (2026-12-25)

- One `CiliumNetworkPolicy` per media app (Jellyfin, Sonarr, Radarr, Prowlarr, qBittorrent, Configarr), default deny in both directions (PR #58). Configarr's pod got the label `app=configarr`. Rules and method are in `docs/policies.md` section A.
- Audit first: per-pod `PolicyAuditMode` (no Cilium chart change), every UI through the Gateway, app to app calls, a Configarr run, internet calls and BitTorrent traffic gave no unexpected audited flow, only the deliberate controls.
- Enforced one pod at a time by restarting the pods (Prowlarr, Radarr, Sonarr, Jellyfin, qBittorrent). Checked on each: allowed calls answer, Gateway answers, `10.0.0.250` and `10.0.0.1` time out, unlisted app to app calls time out. qBittorrent is `connected` with 60 DHT nodes and receives peers on 6881. Dropped flows after enforcement: only the deliberate control.
- Not checked by a real use: video playback, the Prowlarr indexer sync button and the "Test" button in Sonarr and Radarr (the underlying connections were tested with `curl`). A restarted or new pod starts enforced, so a Configarr run at 04:30 is the first unattended test.

## Hubble UI through the Gateway (2026-12-25)

- `HTTPRoute` `hubble` in `kube-system` on the internal Gateway (`lan-tls`), `https://hubble.k8s.ghiot.ca`, backend Service `hubble-ui` port 80 (PR #60, folder `kubernetes/infra/network/hubble-route/`, its own app because the Cilium chart has no HTTPRoute option and Cilium is manual sync). Written by the owner, reviewed here.
- Checked: Argo CD app Synced and Healthy, route Accepted, HTTPS 200 with a valid certificate, HTTP redirects with a 301. Not checked in a browser: that the UI shows flows.
- Like the other UIs it has no login, anyone on the LAN can see all flows. A new `app.yaml` folder can take up to 3 minutes to appear in Argo CD (the ApplicationSet polls Git).

## NFS through a PV and PVC, media on restricted (2026-12-25)

- PersistentVolume `media-nfs` (the Synology share, `10.0.0.250:/volume1/media`, RWX, `Retain`, mount options `nfsvers=3`, `hard`, `nolock` as on the old inline mounts) and PVC `media-data`, in the app `kubernetes/infra/storage/media-nfs/` (PR #62). Sonarr, Radarr, qBittorrent and Jellyfin mount the claim at `/data` (Jellyfin read-only).
- Checked after the sync: all four see the same folders, `vers=3,hard,nolock`, a write and a hardlink on the share work (same inode), Jellyfin refuses writes, qBittorrent is `connected`, the UIs answer. The owner played a movie in Jellyfin after the move and the network policies (2026-12-25), so playback through both works. Not checked: a real import after the move, a node reboot.
- `media` now has `pod-security.kubernetes.io/enforce: restricted` (server dry-run of the label gave no warning for the running pods). `argocd`, `cert-manager` and `gateway` stay on `baseline` for now.

## PodSecurity restricted for argocd, cert-manager and gateway (2026-12-26)

- `enforce: restricted` in `kubernetes/infra/system/namespaces/` for the three namespaces, so all four namespaces of the repo enforce `restricted`.
- Checked before: a server dry-run of the label gave no warning for the 10 running pods, and the pod templates of the rendered Argo CD and cert-manager charts (11 workloads, among them the Argo CD Redis init hook job) were admitted in a throwaway namespace with `enforce: restricted` (deleted afterwards). `gateway` has no pods of its own (the Gateway data plane runs in `kube-system`).
- Not checked: a real Argo CD or cert-manager upgrade with new pods (the first one will show it), and a cert-manager install-time hook job (none was rendered).

## Network policies for intel-gpu-plugin, openebs and the cert approver (2026-12-26)

- `CiliumNetworkPolicy` in each app folder (PR #65): the GPU plugin denies everything, the OpenEBS provisioner and the kubelet serving cert approver only call the Kubernetes API server on 6443 (the Cilium entity for the API server), no ingress. The OpenEBS one is a Helm template in the wrapper chart.
- Audit first (per-pod `PolicyAuditMode`), pods recreated with audit set right after start so their startup connections were judged: no audited flow. The approver's source (`v0.12.1`) has no DNS lookup, so no DNS rule.
- Tested under audit and again under enforcement: OpenEBS provisions a volume and deletes it (a temporary StorageClass with reclaim `Delete`, the PV and the host folder are removed by the cleanup pod, nothing left); the approver approves and issues a kubelet serving CSR created as `system:node:m70q` (deleted afterwards, key discarded); the GPU plugin restarted under deny all and the node still advertises `gpu.intel.com/i915` = 1, Jellyfin still encodes with VA-API. No dropped flow.
- Not checked: a GPU pod that starts while the plugin is restarting.

## Network policies for cert-manager (2026-12-28)

- Three `CiliumNetworkPolicy` objects in the wrapper chart (`templates/network-policy.yaml`, PR #72): controller (API server, DNS, internet on 443 and on 53 for the DNS-01 self check, no ingress), webhook (the API server on 10250 in, the API server out), cainjector (the API server only).
- Audit first (per-pod audit mode, pods recreated with audit set at once): no audited flow, the controller reached Cloudflare's nameservers on 53 and the Cloudflare and Let's Encrypt APIs on 443.
- A DNS-01 issuance stalled for days of testing ("DNS record not yet propagated"), with and without the policies. Cause: DNS filtering on the server network answered port 53 itself, cached the first empty answer (negative cache of about 30 minutes) and hid the TXT record. Found by querying an address with no DNS server (it answered), and by a SOA TTL that counted down. Fixed by removing the filter from the server network, see the DNS note in `docs/policies.md`.
- Enforced by recreating the three pods without audit mode (`policy-enabled: both`). A staging certificate (a throwaway name on Let's Encrypt staging, deleted afterwards) was issued in about 80 seconds under enforcement, no dropped flow, and the Certificate passed through the webhook.
- Not checked: the production wildcard renewal (due 2027-02-14, a staging issuance is the proxy), and the Argo CD upgrade path of the policy template.

## Memory limits re-check (2026-12-30)

- `kubectl top` a week after the limits went live: node at 4.5 GiB of 15 GiB (30%), every container well under its limit (Argo CD controller 164Mi of 1Gi, Cilium agent 247Mi of 1Gi, Jellyfin 247Mi of 3Gi, Sonarr and Radarr about 230Mi of 1Gi each, the rest 6 to 140Mi). The `media` quota is at 7.5 GiB of 12 GiB in limits and 1.5 GiB of 4 GiB in requests, no change.
- One real finding: the Hubble UI backend was OOM killed 4 times at its 128Mi limit (the last on 2026-12-27, while the UI streamed flows), 34Mi at rest. Limit raised to 256Mi (PR #80 for `kubernetes/infra/network/cilium/values.yaml`), synced by hand on 2026-12-30: the diff was only that limit, the new pod was Ready, the Hubble UI answered 200 again after a few seconds, all 22 apps Synced and Healthy. Not checked: whether 256Mi holds while the UI streams flows.
- Not covered: the Hubble certificate generation job (the chart has no key for it, it runs for seconds).
- Not a memory problem: on 2026-12-25 at 09:38 UTC `cilium-operator`, `kube-controller-manager` and `kube-scheduler` each restarted once after losing their leader election lease at the same moment (an API server stall, not seen again).

## Network policies for argocd (2026-12-29)

- Seven `CiliumNetworkPolicy` objects in the wrapper chart (`templates/network-policy.yaml`, PR #77), one per component plus the `redis-secret-init` hook Job (without its rule a sync of Argo CD would hang on the hook). The chart's own 6 plain `NetworkPolicy` objects are ingress only, so they stay and add up. Dex is disabled (`dex.enabled: false`, no SSO configured), so it has no policy.
- Traffic read first with Hubble and Cilium's connection table (the controller, the ApplicationSet controller, the server and the notifications controller use the API server and the repo-server on 8081, three components use Redis, only the repo-server reaches GitHub and the Helm repositories on 443).
- Audit first (per-pod audit mode, policies applied by hand): no audited flow in steady state with UI and API calls through the Gateway and a hard refresh of all apps. Six pods recreated one at a time to judge startup, the only audit lines were connections to the old Redis pod's IP.
- Enforced by an Argo CD sync with pruning (Dex removed, pods rolled, the init hook Job succeeded). All 22 apps Synced and Healthy, no dropped flow, UI answers 200 through the Gateway. The controller also ran enforced for several minutes before the sync with only forwarded flows.
- Not checked: a Slack notification (only sent on events), and the next Argo CD chart upgrade (the hook Job under the policy).

## CI: schema download retries (2026-12-28)

- `scripts/k8s-validate.sh` renders each app once and runs kubeconform up to 3 times when the output says `failed downloading schema` (raw.githubusercontent.com sometimes fails or throttles a runner: it hit PR #68 and PR #73, 9 schemas in one run). A real validation error is never retried. Tested with a fake kubeconform (flake, real error, permanent failure) and on the real apps (all valid, same counts, exit 0; a deliberately broken manifest still exits 201).
- `.github/workflows/lint.yml`: the kubeconform schemas moved out of the big cache into their own small cache (restore at the start, `actions/cache/save` with `if: always()` after the hooks, a key per run), so a run that dies on a failed download keeps the schemas it did fetch.
- Not checked in CI yet: the first runs on the new cache keys. If the flake keeps coming back, the next step is to vendor the few CRD schemas into the repo.

## Radarr 7.2.0.11156 (2027-01-01)

- Pre-releases are accepted for Radarr, like Sonarr v5: Renovate cannot tell them apart by tag (`7.2.0.11156` is a GitHub pre-release, the stable `7.1.2.11103` was skipped), so no version cap was added.
- Config backed up first with `task backup:config APP=radarr` (12M, readable), then PR #6 merged. Argo CD rolled the Deployment out by itself (new pod Ready in under a minute, digest `fdb20f9f...` matching the registry digest I read before the merge), the app is Synced and Healthy, the log shows the database migrations ending at 245 without an error.
- Not validated: the end-to-end movie test (still in the TODO), and a rollback (the database migrated forward, a downgrade means `task restore:config`).

## Admission policies on Deny (2027-01-01)

- Read-only check first: a server-side dry run of a copy of every live pod in `media`, `argocd`, `cert-manager` and `gateway` (18 pods) and of the Configarr CronJob template: no finding for `pod-baseline` or `homelab-conventions`. The Jellyfin `runAsNonRoot` finding was stale (the pod sets it, user 1000).
- `pod-baseline` and `homelab-conventions` moved from `[Warn, Audit]` to `[Deny, Audit]` (PR #85). `policy-test` got its own `-test` bindings with `[Warn, Audit]`, so `task test:pod-policy` still reads the verdicts of its dry runs (all as expected after the change).
- Checked live after the sync: bindings show `Deny,Audit`, good pods pass in `media` and `argocd`, a `:latest` image in `media` is refused by `homelab-conventions`, the same pod only warns in `policy-test`, all 22 apps Synced and Healthy.
- Not separately proven: a `Deny` by `pod-baseline` itself. PodSecurity `restricted` (the namespace labels) refuses any baseline violation first, which is the intended second line.
- The `media` LimitRange (`memory-defaults`) adds a default memory limit, so the memory limit rule never flags a missing limit in `media`. It does in the other namespaces.
- Emergency removal: `kubectl delete validatingadmissionpolicybinding <name>`.

## Image vulnerability scan, local task (2027-01-01)

- `task scan:images` (`scripts/scan-images.sh`): Trivy on every image of the running pods (27 distinct, digests included), HIGH and CRITICAL with a fix, report only (exit code 1 only when an image cannot be scanned). Optional name filter: `task scan:images -- radarr`. Reads `.trivyignore.yaml`, checked with a throwaway ignore file: one accepted CVE id removed its rows from the report.
- First read-only run: 3 CRITICAL and about 750 HIGH rows (one row per package and CVE). Five images clean (the three cert-manager images, `hubble-relay`, `operator-generic`). The worst is the OpenEBS provisioner 4.6.0 (2 CRITICAL, 281 HIGH, old Alpine base and the Go standard library). CoreDNS and the kube-* images come with Talos and Kubernetes, so they change with the upgrade (PRs #20 and #19). Not a gate on purpose: it would be red on day one.
- Not checked: whether a newer tag fixes each finding, the findings without a fix (`--ignore-unfixed`), and the same scan in CI (no cluster, no warm cache).

## Argo CD projects (2027-01-01)

- Projects `infra` (10 namespaces, 15 cluster-scoped kinds, taken from the live apps) and `apps` (`media` only, no cluster-scoped kind), and the `default` project locked (no repo, no destination, no cluster kind), in `kubernetes/argocd/projects/` (PR #88). The ApplicationSet sets `project` from the folder (`index .path.segments 1`), `app.yaml` is unchanged. The root app runs in `infra`, syncs `kubernetes/argocd` recursively (without its own file) and `task bootstrap:cluster` applies the projects before it.
- Rollout by hand in this order: `infra` and `apps` applied, PR merged (21 apps moved, all Synced and Healthy), `root-app.yaml` applied (root moved, `default` locked). Ending state: 22 apps Synced and Healthy, no condition on any app.
- Tested live with two throwaway apps (deleted): an app in `default` is refused for its repo and its destination, an app in `apps` that contains a `PersistentVolume` fails its sync with "not permitted in project apps" before anything is applied.
- Not checked: that Helm dependency repositories need no entry in `sourceRepos` beyond the fact that the syncs kept working, and the next Argo CD chart upgrade (a new cluster-scoped kind would need a line in `infra.yaml`).

## Stricter checks in the hooks (2027-01-01)

- Measured first, with copies of the Radarr Deployment that each lose one convention: the Trivy hook (MEDIUM and above) already caught `runAsNonRoot` (KSV-0012), `allowPrivilegeEscalation` (KSV-0001), seccomp (KSV-0104) and `:latest` or no tag (KSV-0013). It missed drop ALL (KSV-0003) and the memory limit (KSV-0018), both LOW. No new tool (kube-linter, Kyverno) was added: they overlap with Trivy for six conventions.
- `task scan:iac` and the `trivy-config` hook now fail on LOW too. Accepted in `.trivyignore.yaml`, each with a statement: no CPU limits (KSV-0011), uid and gid 1000 (KSV-0020, KSV-0021), memory-only LimitRange and quota in `media` (KSV-0039, KSV-0040), locally redundant state storage (AZU-0058).
- KSV-0110 (workload in the default namespace) was fixed instead of accepted: `namespace: media` added to the 19 Deployment, CronJob, Service, PVC and ConfigMap manifests of the media apps. The rendered output of the six apps differs only by those lines.
- Checked: the scan passes on the repo, the drop-ALL and no-memory-limit copies are flagged and exit 1.
- Not covered: the hooks only read manifests written in the repo, not the output of third-party Helm charts (the `Deny` policies cover those at the API server). Kyverno CLI on the CEL policies is an option after the workload-kind policies.

## CPU requests on Argo CD, Cilium and Hubble (2027-01-01)

- Found while challenging the "no CPU limits" decision: the 6 Argo CD components, the Cilium agent, Envoy and operator, and the Hubble containers had no CPU request, so under contention a media app (which has requests) would have won CPU over the CNI. Requests added in the Helm values (Argo CD controller 100m, repo-server 50m, server 25m, the others 10m; Cilium agent 100m, Envoy and operator 25m, Hubble 10m each), sized from `kubectl top`, about 0.4 of the 15.95 CPUs allocatable.
- Still no CPU limits, on purpose: a limit throttles a pod on a node that sits at a few percent CPU. The reason is now written in `.trivyignore.yaml` (the KSV-0011 statement said AGENTS.md asks for memory limits only, which AGENTS.md does not say).
- Checked: both charts rendered before and after differ only by the CPU request lines. Not covered: the short Jobs (`argocd-redis-secret-init`, the Hubble certificate jobs, the chart has no key for them). No CPU contention was ever observed on this node, so this is a guard and not a fix for an observed problem.
