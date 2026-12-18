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
   (with kubelet-serving-cert-approver), the Intel GPU device plugin, then the arr apps

## Checks

- `nslookup jellyfin.k8s.ghiot.ca` must return the private Gateway IP. Routers with DNS rebinding protection (the Rogers gateway) strip private addresses from the answer: use another router or `/etc/hosts`
- Jellyfin hardware transcoding: Dashboard, Playback, enable QSV (the pod requests `gpu.intel.com/i915` from the Intel GPU device plugin, a `/dev/dri` hostPath is refused by PodSecurity)

## Adding an app

Create `kubernetes/{infra,apps}/<group>/<app>/` with an `app.yaml` (`namespace`, `autoSync`) and either a
`kustomization.yaml` (own manifests) or a `Chart.yaml` wrapper chart (third-party Helm chart plus `values.yaml`).
The ApplicationSet picks it up after merge to main.
