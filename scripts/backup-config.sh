#!/usr/bin/env bash
# Back up the /config volume of one media app to ~/homelab-backups (outside the repository:
# the files contain API keys). The tar is taken from the running pod, so a SQLite database
# can be mid-write. For Sonarr, Radarr and Prowlarr prefer their own backup zip (System,
# Backup) when restoring, and use this tar as the fallback.
# Usage: scripts/backup-config.sh <app>   (sonarr, radarr, prowlarr, qbittorrent, jellyfin)
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <app>" >&2
  exit 2
fi
app=$1
namespace=media
dest="${HOME}/homelab-backups"
mkdir -p "${dest}"
chmod 700 "${dest}"

file="${dest}/${app}-config-$(date +%Y%m%d-%H%M%S).tar.gz"
umask 077
# Rebuildable or bulky data is left out: posters, logs, caches, transcodes, Jellyfin metadata images
kubectl -n "${namespace}" exec "deploy/${app}" -- tar -czf - -C /config \
  --exclude=./MediaCover --exclude=./logs --exclude=./Logs --exclude=./log \
  --exclude=./cache --exclude=./transcodes --exclude=./metadata --exclude=./data/transcodes \
  . >"${file}"

size=$(du -h "${file}" | cut -f1)
echo "Backup of ${app}: ${file} (${size})" >&2
tar -tzf "${file}" >/dev/null
echo "Archive is readable. Copy ${dest} off this laptop, it holds API keys." >&2
