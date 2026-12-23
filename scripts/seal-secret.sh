#!/usr/bin/env bash
# Seal one secret value read from the terminal (hidden input) into a SealedSecret file.
# The value never lands in a file, an argument or the shell history: it goes through a pipe
# to kubectl (dry run, nothing is created in the cluster) and then to kubeseal.
# Usage: scripts/seal-secret.sh <secret-name> <namespace> <key> <output-file>
set -euo pipefail

if [[ $# -ne 4 ]]; then
  echo "Usage: $0 <secret-name> <namespace> <key> <output-file>" >&2
  exit 2
fi
name=$1
namespace=$2
key=$3
out=$4

if [[ -e "${out}" ]]; then
  read -r -p "${out} exists, overwrite? [y/N] " answer
  [[ "${answer}" == "y" ]] || {
    echo "Aborted." >&2
    exit 1
  }
fi

value=""
read -r -s -p "Value for ${namespace}/${name} key ${key}: " value || [[ -n "${value}" ]]
echo >&2
[[ -n "${value}" ]] || {
  echo "Empty value, nothing written." >&2
  exit 1
}

# Write to a temporary file first, so a failure never truncates an existing sealed file
tmp=$(mktemp)
trap 'rm -f "${tmp}"' EXIT
printf '%s' "${value}" \
  | kubectl create secret generic "${name}" --namespace "${namespace}" \
    --from-file="${key}=/dev/stdin" --dry-run=client -o yaml \
  | kubeseal --format yaml >"${tmp}"
mv "${tmp}" "${out}"
trap - EXIT
echo "Sealed ${namespace}/${name} (${key}) into ${out}" >&2
