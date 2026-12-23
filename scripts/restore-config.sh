#!/usr/bin/env bash
# Restore the /config volume of one media app from a tar made by scripts/backup-config.sh.
# It scales the app to 0, extracts the archive into the PVC from a helper pod (same image and
# user as the app) and scales the app back to 1. The files in the archive overwrite the ones in
# the volume, the SQLite journal files (-wal, -shm) are removed first.
# Usage: scripts/restore-config.sh <app> <backup.tar.gz> [--dry-run]
#   --dry-run: mount the volume read-only in the helper pod and extract into /tmp only. The app
#   keeps running and nothing in /config is touched.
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
helper="restore-${app}"
[[ -f "${backup}" ]] || {
  echo "No such file: ${backup}" >&2
  exit 1
}
tar -tzf "${backup}" >/dev/null

image=$(kubectl -n "${namespace}" get "deploy/${app}" -o jsonpath='{.spec.template.spec.containers[0].image}')
read_only=false
[[ "${dry_run}" == true ]] && read_only=true

if [[ "${dry_run}" == false ]]; then
  echo "This replaces the config of ${app} with ${backup}." >&2
  read -r -p "Type the app name (${app}) to continue: " answer
  [[ "${answer}" == "${app}" ]] || {
    echo "Aborted." >&2
    exit 1
  }
  scripts/backup-config.sh "${app}"
  kubectl -n "${namespace}" scale "deploy/${app}" --replicas=0
  kubectl -n "${namespace}" wait --for=delete pod -l "app=${app}" --timeout=120s || true
fi

cleanup() {
  kubectl -n "${namespace}" delete pod "${helper}" --ignore-not-found --wait=false >/dev/null
}
trap cleanup EXIT

overrides=$(
  cat <<JSON
{"spec":{"securityContext":{"runAsUser":1000,"runAsGroup":1000,"fsGroup":1000,"runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}},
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
kubectl -n "${namespace}" scale "deploy/${app}" --replicas=1
kubectl -n "${namespace}" rollout status "deploy/${app}" --timeout=180s
echo "Restored ${app} from ${backup}. A safety backup of the previous state is in ~/homelab-backups." >&2
