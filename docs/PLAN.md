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

- [x] Sealed Secrets, then back up its sealing key outside the repo
- [x] cert-manager
- [x] Cloudflare API token as a SealedSecret (`Zone:DNS:Edit` and `Zone:Zone:Read` on `ghiot.ca`), then the ClusterIssuer (`cloudflare-cluster-issuer`)
- [x] OpenEBS hostpath
- [x] Metrics Server plus kubelet-serving-cert-approver (pin both versions)
- [ ] arr stack: Prowlarr, Sonarr, Radarr, qBittorrent (shared `/data` mount, default-deny network policies)
- [x] Intel GPU device plugin for Jellyfin QSV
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
- How devices at home resolve `*.k8s.ghiot.ca`. The Rogers gateway strips private IPv4 addresses from DNS answers (rebinding protection, cannot be disabled, also affects queries to `1.1.1.1`), and its DHCP cannot be disabled or told to hand out another DNS server (only the address range can be changed). For now: `/etc/hosts` on the Mac. Tailscale for access away from home is needed either way.
  - **Own router**, Rogers gateway in bridge mode, local DNS record for the wildcard. Cleanest, costs hardware.
    - Chosen and bought: **UniFi Dream Router 7** (UDR7). Wi-Fi 7 and 2.5G ports included, a second access point only if coverage is poor.
    - Before the switch: test bridge mode on the Rogers gateway's 2.5G port (speed test), and check nothing needed depends on the Rogers Wi-Fi.
    - Keep `10.0.0.0/24` so nothing in the repo changes. Set the DHCP range to end before `.128` (for example `.50` to `.127`), so `.128` (node), `.200-.220` (Cilium pool) and `.250` (NAS) are never handed out.
    - Add the local DNS record for `*.k8s.ghiot.ca` to `10.0.0.200` and drop the `/etc/hosts` entries. Wildcard records are not officially confirmed on UniFi. Fallback: one record per app, automated with external-dns and its UniFi webhook.
    - Move the qBittorrent port forward (`6881`, TCP and UDP, to `10.0.0.205`) to the UDR7.
  - **Public `AAAA` record** pointing to the node, plus a host-network proxy to the Gateway (LAN clients only) and a dynamic DNS updater for prefix changes. Free, IPv6 devices only. IPv6 answers were tested to pass the router, the full path was not. Prototype first and verify it is not reachable from the internet.
- Whether to add External Secrets with Azure Key Vault later (optional exercise)

## 7. Ideas for later

Kargo, Argo Rollouts, Tetragon, Crossplane, OpenTelemetry, Pocket ID SSO for Argo CD, Kyverno, vCluster, KEDA, a Go operator, Immich, Paperless-ngx, Homepage, Gatus.
