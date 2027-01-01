#!/usr/bin/env bash
# Scan the container images that run in the cluster for known vulnerabilities (Trivy, HIGH and
# CRITICAL, only findings that have a fix). The image list comes from the live pods (containers and
# init containers), so it is exactly what runs, digests included. Report only: the exit code is 0
# even with findings, and 1 only if an image could not be scanned. Many findings sit in images we
# do not build (Talos and Kubernetes components, upstream base images), so they cannot all be fixed
# here. Accepted findings go in .trivyignore.yaml under `vulnerabilities:` with a statement.
# The first run downloads the Trivy database and the image layers (a few GB, cached afterwards).
# Usage: scripts/scan-images.sh [substring]   (only the images whose name contains the substring)
set -euo pipefail

for tool in kubectl trivy jq; do
  command -v "${tool}" >/dev/null || {
    echo "${tool} is required" >&2
    exit 2
  }
done

repo_root=$(git rev-parse --show-toplevel)
cd "${repo_root}"
filter=${1:-}

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

kubectl get pods -A -o json \
  | jq -r '[.items[] | (.spec.containers + (.spec.initContainers // []))[].image] | unique[]' \
  | grep -F -- "${filter}" >"${work}/images.txt" || {
    echo "no running image matches '${filter}'" >&2
    exit 2
  }

count=$(wc -l <"${work}/images.txt" | tr -d ' ')
echo "Scanning ${count} image(s), HIGH and CRITICAL with a fix (report only)..."

failed=0
n=0
while IFS= read -r image; do
  n=$((n + 1))
  report="${work}/$(printf '%03d' "${n}").json"
  if ! trivy image --quiet --image-src remote --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed \
    --ignorefile .trivyignore.yaml --format json --output "${report}" "${image}" 2>"${work}/error.log"; then
    reason=$(tail -n 1 "${work}/error.log" || true)
    echo "FAILED to scan ${image}: ${reason}" >&2
    failed=1
    rm -f "${report}"
  fi
done <"${work}/images.txt"

shopt -s nullglob
reports=("${work}"/*.json)
if ((${#reports[@]} == 0)); then
  echo "no report to show" >&2
  exit 1
fi

echo
printf '%-10s %-5s %s\n' CRITICAL HIGH IMAGE
jq -r '
  [.Results[]?.Vulnerabilities[]?] as $v
  | "\([$v[] | select(.Severity == "CRITICAL")] | length)\t\([$v[] | select(.Severity == "HIGH")] | length)\t\(.ArtifactName | split("@")[0])"
' "${reports[@]}" | sort -t$'\t' -k1,1nr -k2,2nr | awk -F'\t' '{ printf "%-10s %-5s %s\n", $1, $2, $3 }'

echo
echo "CRITICAL findings (a row per package and CVE):"
critical=$(jq -r '
  .ArtifactName as $a
  | .Results[]?.Vulnerabilities[]?
  | select(.Severity == "CRITICAL")
  | "\($a | split("@")[0])\t\(.VulnerabilityID)\t\(.PkgName) \(.InstalledVersion) -> \(.FixedVersion)"
' "${reports[@]}")
if [[ -n "${critical}" ]]; then
  printf '%s\n' "${critical}" | awk -F'\t' '{ printf "  %s\n    %s  %s\n", $1, $2, $3 }'
else
  echo "  none"
fi

echo
echo "Counts are one row per package and CVE, not unique CVEs. Full detail: trivy image <image>."
exit "${failed}"
