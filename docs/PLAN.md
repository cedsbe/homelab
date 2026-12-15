# Plan

Status: scaffold only. Nothing has been applied to a cluster and no YAML has been validated.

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
- [ ] Apply config, bootstrap etcd, fetch kubeconfig

## 3. Network checks (Rogers Xfinity gateway)

- [x] Confirm subnet and DHCP range
- [ ] `nslookup jellyfin.k8s.ghiot.ca` returns the private Gateway IP (DNS rebinding protection)
- [ ] Check Advanced Security does not block LAN traffic
- [ ] Reserve a DHCP lease or static IP for the node

## 4. Add to the repo

Order matters: each item depends on the ones before it.

- [ ] Sealed Secrets, then back up its sealing key outside the repo
- [ ] cert-manager
- [ ] Cloudflare API token as a SealedSecret (`Zone:DNS:Edit` and `Zone:Zone:Read` on `ghiot.ca`), then the ClusterIssuer (`cloudflare-cluster-issuer`)
- [ ] OpenEBS hostpath
- [ ] Metrics Server plus kubelet-serving-cert-approver (pin both versions)
- [ ] arr stack: Prowlarr, Sonarr, Radarr, qBittorrent (shared `/data` mount, default-deny network policies)
- [ ] Intel GPU device plugin for Jellyfin QSV (check if the `/dev/dri` hostPath is enough)
- [ ] Tailscale subnet router advertising only the Gateway /32
- [ ] Later: VolSync backups (NAS and R2, test a restore), VictoriaMetrics, tuppr, external-dns

## 5. Before archiving `cedsbe/home-infra`

- [ ] Move live Terraform (Cloudflare, Azure) to `terraform/`, keep the state keys
- [ ] Update Azure OIDC federated credential subjects for the new repo name and ID
- [ ] Disable Renovate there and close its PRs
- [ ] Rotate active tokens or make the repo private (encrypted git-crypt blobs stay visible in a public repo)
- [ ] Add a README link to the new repo, then `gh repo archive cedsbe/home-infra`

## 6. Open decisions

- Where Home Assistant runs: separate device (recommended), a VM on the Synology if it supports Virtual Machine Manager, or in-cluster with `hostNetwork: true`. Depends on the Synology model.
- Whether to add External Secrets with Azure Key Vault later (optional exercise)

## 7. Ideas for later

Kargo, Argo Rollouts, Tetragon, Crossplane, OpenTelemetry, Pocket ID SSO for Argo CD, Kyverno, vCluster, KEDA, a Go operator, Immich, Paperless-ngx, Homepage, Gatus.
