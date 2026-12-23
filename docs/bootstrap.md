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

## Argo CD

Argo CD manages itself: `kubernetes/infra/system/argocd` is a wrapper chart (manual sync, like Cilium).
`bootstrap/helmfile.yaml` installs the same chart on a fresh cluster, after that Helm no longer owns anything.

- UI: `https://argocd.k8s.ghiot.ca` (LAN only, HTTPRoute on the `internal` Gateway, TLS ends at the Gateway).
  Before the route exists: `kubectl -n argocd port-forward svc/argocd-server 8080:80`.
- Initial admin password: secret `argocd-initial-admin-secret` in the `argocd` namespace.
- Upgrade: Renovate opens a PR for the chart in `Chart.yaml`. Read the release notes, `task helm:deps` if the lock
  needs a refresh, merge, then review the diff and sync by hand: `argocd app diff argocd --core`, then
  `argocd app sync argocd --core --server-side` (run with the `argocd` namespace as the kubectl context namespace).
- Rollback: `git revert` the merge, then the same manual sync. If Argo CD itself is broken, apply the chart directly:
  `helmfile -f bootstrap/helmfile.yaml -l name=argocd sync --skip-needs=true`, then adopt it again with a sync.
- Notifications: Slack channel `#homelab-alerts`, bot `Argo CD` with the `chat:write` scope, invited to the channel.
  Triggers: `on-health-degraded` and `on-sync-failed`, for every app. The bot token (`xoxb-`) is the SealedSecret
  `kubernetes/infra/system/argocd/templates/notifications-secret.yaml`. To rotate it:
  `task seal:value NAME=argocd-notifications-secret NAMESPACE=argocd KEY=slack-token OUT=kubernetes/infra/system/argocd/templates/notifications-secret.yaml`
  First cutover on a cluster that already has the Helm-created (empty) secret: the sealed-secrets controller refuses
  to replace a secret it does not own and gives up. Delete that empty secret, then delete the `SealedSecret` and sync
  again, and restart the notifications controller. A fresh cluster does not need this.
  Test: `argocd admin notifications template notify app-health-degraded <app> --recipient slack:homelab-alerts --namespace argocd`
