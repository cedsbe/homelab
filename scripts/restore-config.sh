#!/usr/bin/env bash
# Restore the /config volume of one media app from a tar made by scripts/backup-config.sh.
# It pauses the Argo CD application controller (otherwise selfHeal scales the app back up within
# seconds), scales the app to 0, extracts the archive into the PVC from a helper pod (same image
# and user as the app), scales the app back to 1 and resumes Argo CD. The files in the archive
# overwrite the ones in the volume, the SQLite journal files (-wal, -shm) are removed first.
# An exit trap scales the app back up and resumes Argo CD on any error or Ctrl-C.
# Usage: scripts/restore-config.sh <app> <backup.tar.gz> [--dry-run]
#   --dry-run: mount the volume read-only in the helper pod and extract into /tmp only. The app
#   keeps running, Argo CD keeps running and nothing in /config is touched.
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
  echo "Usage: $0 <app> <backup.tar.gz> [--dry-run]" >&2
  exit 2
fi
app=$1
backup=$2
dry_run=false
[[ "${3:-}" == "--dry-run" ]] && dry_run=true
namespace=media
helper="restore-${app}-$(date +%s)"
argocd_controller=argocd-application-controller
argocd_replicas=1
argocd_paused=false
app_scaled_down=false
[[ -f "${backup}" ]] || {
  echo "No such file: ${backup}" >&2
  exit 1
}
tar -tzf "${backup}" >/dev/null

image=$(kubectl -n "${namespace}" get "deploy/${app}" -o jsonpath='{.spec.template.spec.containers[0].image}')
read_only=false
[[ "${dry_run}" == true ]] && read_only=true

cleanup() {
  local status=$?
  kubectl -n "${namespace}" delete pod "${helper}" --ignore-not-found --wait=true --timeout=60s >/dev/null 2>&1 || true
  if [[ "${app_scaled_down}" == true ]]; then
    echo "Scaling ${app} back to 1." >&2
    kubectl -n "${namespace}" scale "deploy/${app}" --replicas=1 >/dev/null || echo "FAILED to scale ${app} back up, do it by hand." >&2
  fi
  if [[ "${argocd_paused}" == true ]]; then
    echo "Resuming the Argo CD application controller." >&2
    kubectl -n argocd scale "sts/${argocd_controller}" --replicas="${argocd_replicas}" >/dev/null || echo "FAILED to resume Argo CD: kubectl -n argocd scale sts/${argocd_controller} --replicas=${argocd_replicas}" >&2
    kubectl -n argocd rollout status "sts/${argocd_controller}" --timeout=120s >/dev/null || echo "Argo CD controller is not ready yet, check it." >&2
  fi
  exit "${status}"
}
trap cleanup EXIT

if [[ "${dry_run}" == false ]]; then
  echo "This replaces the config of ${app} with ${backup}." >&2
  read -r -p "Type the app name (${app}) to continue: " answer
  [[ "${answer}" == "${app}" ]] || {
    echo "Aborted." >&2
    exit 1
  }
  scripts/backup-config.sh "${app}"
  # selfHeal would undo the scale to 0 within seconds, and the ApplicationSet puts a paused
  # sync policy back, so stop the controller itself for the duration of the restore.
  argocd_replicas=$(kubectl -n argocd get "sts/${argocd_controller}" -o jsonpath='{.spec.replicas}')
  [[ "${argocd_replicas}" -ge 1 ]] || argocd_replicas=1
  argocd_paused=true
  kubectl -n argocd scale "sts/${argocd_controller}" --replicas=0 >/dev/null
  kubectl -n argocd wait --for=delete pod -l "app.kubernetes.io/name=${argocd_controller}" --timeout=90s >/dev/null
  echo "Argo CD application controller paused." >&2
  app_scaled_down=true
  kubectl -n "${namespace}" scale "deploy/${app}" --replicas=0 >/dev/null
  kubectl -n "${namespace}" wait --for=delete pod -l "app=${app}" --timeout=120s
fi

overrides=$(
  cat <<JSON
{"spec":{"terminationGracePeriodSeconds":1,"securityContext":{"runAsUser":1000,"runAsGroup":1000,"fsGroup":1000,"runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}},
"containers":[{"name":"restore","image":"${image}","command":["sleep","600"],
"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}},
"volumeMounts":[{"name":"config","mountPath":"/config","readOnly":${read_only}},{"name":"tmp","mountPath":"/tmp"}]}],
"volumes":[{"name":"config","persistentVolumeClaim":{"claimName":"${app}-config","readOnly":${read_only}}},{"name":"tmp","emptyDir":{}}]}}
JSON
)
kubectl -n "${namespace}" run "${helper}" --image="${image}" --restart=Never --overrides="${overrides}" >/dev/null
kubectl -n "${namespace}" wait --for=condition=Ready "pod/${helper}" --timeout=120s >/dev/null

if [[ "${dry_run}" == true ]]; then
  kubectl -n "${namespace}" exec -i "${helper}" -- sh -c 'mkdir -p /tmp/restore-test && tar -xzf - -C /tmp/restore-test && ls /tmp/restore-test | head -20 && echo "files: $(find /tmp/restore-test -type f | wc -l)" && echo "current /config:" && ls /config | head -20' <"${backup}"
  echo "Dry run done: the volume mounted and the archive extracts. Nothing was changed." >&2
  exit 0
fi

kubectl -n "${namespace}" exec -i "${helper}" -- sh -c 'rm -f /config/*.db-wal /config/*.db-shm && tar -xzf - -C /config' <"${backup}"
kubectl -n "${namespace}" delete pod "${helper}" --wait=true --timeout=60s >/dev/null
kubectl -n "${namespace}" scale "deploy/${app}" --replicas=1 >/dev/null
app_scaled_down=false
kubectl -n "${namespace}" rollout status "deploy/${app}" --timeout=180s
echo "Restored ${app} from ${backup}. A safety backup of the previous state is in ~/homelab-backups." >&2
# The exit trap resumes Argo CD.
