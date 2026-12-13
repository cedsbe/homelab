# homelab

Single-node Talos Linux Kubernetes cluster on a Lenovo ThinkCentre M70q (i7-10700T, 16 GB RAM), GitOps with Argo CD.

Successor of `cedsbe/home-infra` (archived), rebuilt for Canada.

## Stack

| Layer | Choice |
|---|---|
| OS | Talos Linux, bare metal, config rendered with topf |
| CNI / LB / Gateway | Cilium (kube-proxy replacement, LB IPAM + L2, Gateway API) |
| GitOps | Argo CD |
| Certificates | cert-manager, Let's Encrypt DNS-01 via Cloudflare |
| Storage | OpenEBS hostpath (local), NFS from Synology (media) |
| Secrets | Sealed Secrets (in cluster), SOPS + age (Talos, Terraform, .env) |
| Backups | VolSync to NAS and R2 (later) |
| Media | Jellyfin, Sonarr, Radarr, Prowlarr, qBittorrent |
| Remote access | Tailscale subnet router |
| Updates | Renovate |
| Tooling | mise, Task |

## Layout

```text
.mise.toml  .sops.yaml  Taskfile.yml  renovate.json
talos/        topf config, schematic, machine patches
bootstrap/    helmfile: Gateway API CRDs, Cilium, Argo CD (run once)
kubernetes/
  argocd/     root app, ApplicationSet (one app per folder with an app.yaml)
  infra/      cluster services (network, cert-manager, storage, ...)
  apps/       workloads, one folder per app
terraform/    cloudflare, azure
docs/         runbooks
```

## Getting started

See [docs/bootstrap.md](docs/bootstrap.md).
