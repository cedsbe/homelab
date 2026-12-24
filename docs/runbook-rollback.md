# Runbook: a merged update broke something

Renovate merges some updates by itself (see `docs/PLAN_TODO.md`, section 4). This is the routine when one of them, or one of your own PRs, breaks an app.

## 1. Notice

- Slack `#homelab-alerts`: Argo CD posts when an app is `Degraded` or a sync fails.
- Argo CD UI: `https://argocd.k8s.ghiot.ca`, or `kubectl -n argocd get applications`.
- Find the culprit: `gh pr list --state merged --limit 5`, the merge commit is the squash commit on `main`.

## 2. Stop the bleeding (optional, when the app must work now)

Pin the app to the last good commit. The ApplicationSet allows this one field to differ:

```sh
argocd app set <app> --revision <good-sha> --core
```

(set the kubectl context namespace to `argocd` first). Auto-sync then deploys that commit, and a manual-sync app (Cilium, Argo CD) needs a sync.

## 3. Revert in git

```sh
git switch -c revert-<topic>
git revert <merge-sha>        # a squash merge is a normal commit, no -m needed
task pr
```

Merging needs the `task lint:all` check. If `Lint` itself is broken, merge the PR with the admin bypass (emergencies only).
Then point the app back at `main`: `argocd app set <app> --revision main --core`. Check the app is Synced and Healthy.
Tell Renovate to stop retrying: close its PR, or add an ignore rule, otherwise it reopens the same update.

## 4. When the app also changed its data

Sonarr, Radarr and Prowlarr migrate their SQLite database forward on start. An older version often refuses to open a migrated database, so a revert alone is not enough. Restore the config from before the update:

1. Backups made by `task backup:config APP=<app>` are in `~/homelab-backups/` (Sonarr, Radarr, Prowlarr, qBittorrent, Jellyfin). Make one before a risky merge, and copy the folder off this laptop: it holds API keys.
2. Check a backup first: `task restore:config APP=<app> FILE=<tar> DRY=--dry-run` (read-only, the app keeps running).
3. Restore: `task restore:config APP=<app> FILE=<tar>`. It asks you to type the app name, takes a safety backup of the current state, pauses the Argo CD application controller (selfHeal would scale the app back up within seconds, and the ApplicationSet puts a paused sync policy back), scales the app to 0, extracts into the volume from a helper pod, scales back to 1 and resumes Argo CD. An exit trap does the scale-up and the resume on any error or Ctrl-C. If the script is killed hard, check `kubectl -n argocd get sts argocd-application-controller` (replicas 1) and `kubectl -n media get deploy`. GitOps is off for the minute or two the restore takes
4. Prefer the app's own backup zip when there is one (Sonarr, Radarr, Prowlarr: System, Backup, Restore). The tar is taken from the running pod, so a SQLite database can be caught mid-write.

Left out of the tar on purpose: posters (`MediaCover`), logs, caches, transcodes and Jellyfin `metadata`. They rebuild.

The config volumes are not backed up anywhere else yet (VolSync is on the plan).

## 5. Afterwards

- Write down what broke and why in the PR that reverts it, and fix the Renovate rule if the update should never have auto-merged.
- Phase rules live in `renovate.json`, the phase plan in `docs/PLAN_TODO.md`.
