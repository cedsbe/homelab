# Bootstrap

1. `brew install mise && mise install && mise lock`
2. `age-keygen -o .age/keys.txt`, put the public key in `.sops.yaml`
3. Update the M70q BIOS, boot the Talos ISO built from `talos/schematic.yaml`
4. Render and apply the Talos config with topf, bootstrap etcd, fetch kubeconfig
5. Edit the TODOs: IP pool and Gateway IP (`kubernetes/infra/network`), NFS server and path
   (`kubernetes/apps/media/jellyfin/deployment.yaml`), repo URL in `kubernetes/argocd`
6. `task helm:deps`, then `task bootstrap:cluster`
7. Add under `kubernetes/infra/`, in this order: sealed-secrets (back up its sealing key), cert-manager,
   the Cloudflare token as a SealedSecret plus its ClusterIssuer, openebs, metrics-server
   (with kubelet-serving-cert-approver), then the arr apps

## Checks

- `nslookup jellyfin.k8s.ghiot.ca` must return the private Gateway IP (router DNS rebinding protection)
- Jellyfin hardware transcoding: Dashboard, Playback, enable QSV (needs the Intel GPU device plugin if /dev/dri hostPath is not enough)

## Adding an app

Create `kubernetes/{infra,apps}/<group>/<app>/` with an `app.yaml` (`namespace`, `autoSync`) and either a
`kustomization.yaml` (own manifests) or a `Chart.yaml` wrapper chart (third-party Helm chart plus `values.yaml`).
The ApplicationSet picks it up after merge to main.
