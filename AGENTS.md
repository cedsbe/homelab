# AGENTS.md

Guidance for AI coding agents working in this repo. Open work: `docs/PLAN_TODO.md`, finished work: `docs/PLAN_DONE.md`. When a task is finished, move it from TODO to DONE in the same commit, with the date. If present, `docs/PRIVATE-CONTEXT.md` has background and the reasons behind decisions (local only, gitignored, absent in a fresh clone).

## What this is

Single-node Talos Linux Kubernetes cluster on a Lenovo ThinkCentre M70q Gen 1 (i7-10700T, 16 GB RAM, may grow to 32 GB), in Ottawa, Canada. GitOps with Argo CD. Owner: Cedric (cedsbe), a DevOps engineer, French-speaking Belgian, replies in English. The goal is both a working homelab and hands-on practice, so prefer explicit, readable setups over magic.

## Stack (decided)

- Talos bare metal (no Proxmox), config rendered with topf (not talhelper, it is archived)
- Cilium: kube-proxy replacement, LB IPAM + L2 announcements, Gateway API (standard CRDs v1.6.3 installed first)
- Argo CD (chosen on purpose for experience), Renovate for updates
- cert-manager, Let's Encrypt DNS-01 via Cloudflare, wildcard `*.k8s.ghiot.ca`
- Storage: OpenEBS hostpath for config, NFS from a Synology NAS for media. Never put SQLite-based app config on NFS.
- Secrets: Sealed Secrets in the cluster, SOPS + age for Talos, Terraform and `.env`
- Media: Jellyfin (not Plex), Sonarr, Radarr, Prowlarr, qBittorrent. No Seerr, no Lidarr for now.
- Remote access: Tailscale subnet router. Cloudflare Tunnel only for small public web services, not video.
- Tooling: mise (pinned tools), Task (not just). Mac and Linux only.

## Repo conventions

- Layout: `talos/`, `bootstrap/`, `kubernetes/{argocd,infra,apps}/`, `terraform/`, `docs/`.
- **One rule for apps:** every folder `kubernetes/{infra,apps}/<group>/<app>/` with an `app.yaml` becomes an Argo CD app through the single ApplicationSet in `kubernetes/argocd/sets/applications.yaml`. Do not add one-off Application files.
  - `app.yaml` has `namespace` and `autoSync` (both required). The Argo CD project comes from the folder (`infra` or `apps`, `kubernetes/argocd/projects/`): `apps` may only deploy into `media` and create no cluster-scoped resource, `infra` has an explicit list of namespaces and cluster-scoped kinds, and `default` is locked. A new cluster-scoped kind fails the sync until it is added to the project on purpose.
  - Own manifests: hand-written YAML plus `kustomization.yaml`. Use Kustomize sparingly. Do NOT use the bjw-s `app-template` chart (the owner wants the practice).
  - Third-party Helm charts: wrapper chart (`Chart.yaml` with a dependency, `Chart.lock`, `values.yaml` nested under the dependency name).
  - Plain-manifest folders always need a `kustomization.yaml`, otherwise `app.yaml` would be applied as a manifest.
- Cilium and Argo CD itself are the only apps with `autoSync: false` (manual sync, a bad CNI or Argo CD change can cut Argo CD off). Both are bootstrapped by `bootstrap/helmfile.yaml` from the same wrapper chart, then adopted by Argo CD.
- Workloads: `runAsNonRoot`, `readOnlyRootFilesystem` where possible, drop ALL capabilities, seccomp `RuntimeDefault`, sensible memory limits, `TZ=America/Toronto`.
- Media apps must use the same mount path (`/data`) so hardlinks and atomic moves work.
- Pin versions (charts, images, tools). Renovate bumps them. Talos upgrades must never auto-merge.
- Never commit plaintext secrets. Encrypted files use the `*.sops.*` name. Do not read or print `.age/`, kubeconfig or talosconfig.

## Commands

- `mise install` (tools), `task --list` (all tasks)
- `task helm:deps` writes `Chart.lock` for wrapper charts
- `task backup:config APP=<app>` / `task restore:config APP=<app> FILE=<tar>` back up and restore the `/config` of a media app (`docs/runbook-rollback.md`)
- `task seal:value NAME=<secret> NAMESPACE=<ns> KEY=<key> OUT=<file>` asks for one secret value (hidden input) and writes a SealedSecret. Never ask for a secret value in chat, tell the owner to run this
- `task hooks:install` installs the prek git hooks (once per clone, again after prek is bumped). `task lint` runs the fast hooks on all files, `task lint:all` adds the slow ones (terraform validate, kubeconform, trivy). Config: `.pre-commit-config.yaml`
- CI (`.github/workflows/lint.yml`) runs the same hooks with `task lint:all`. Pin every action by SHA with a version comment. Never bypass the hooks (`--no-verify`). Fix the finding, or document an accepted one (`.trivyignore.yaml` with a statement, `.gitleaks.toml` allowlist)
- `task scan:images [-- <name>]` scans the images running in the cluster with Trivy (HIGH and CRITICAL with a fix, report only). Accepted findings go in `.trivyignore.yaml` under `vulnerabilities:` with a statement
- `task bootstrap:cluster` installs Gateway API CRDs, Cilium, Argo CD, then the root app
- `task talos:upgrade NODE=<ip> IMAGE=<factory image>` (takes an etcd snapshot first)
- Test a branch in Argo CD: `argocd app set <app> --revision <branch>`

## Working with the owner

- Reply in English, concise and structured, metric units.
- Never use em dashes in writing produced for him (docs, comments, commit messages). Reword instead.
- He often asks "what is X?". Explain briefly, then continue.
- Do not claim something works unless it was run. Say what was not validated.
- Do not commit, push, or apply to the cluster unless asked.
- `main` is protected: change it only through a pull request (`git switch -c <topic>`, commit, `task pr`: pushes, opens the PR and enables squash auto-merge). The required check is `task lint:all`. The admin bypass (PR merge with a red check) is for emergencies only.
- Network: the Rogers gateway is in bridge mode and a UniFi Dream Router 7 routes `10.0.0.0/24` (DHCP `.64` to `.127`). Fixed addresses: node `.128`, Gateway `.200`, qBittorrent peer Service `.205`, NAS `.250`. Check before using example IPs.
