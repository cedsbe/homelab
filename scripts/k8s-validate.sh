#!/usr/bin/env bash
# Validate what Argo CD will apply: render every app (helm template or kustomize) and check it
# with kubeconform against the Kubernetes schemas (version from talos/topf.yaml) and the
# CRDs catalog (cert-manager, Cilium, Gateway API, Sealed Secrets, Argo CD, ...).
# Needs network for remote kustomize bases and schemas. Schemas are cached.
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "${repo_root}"

k8s_version=$(sed -n 's/^kubernetesVersion: *//p' talos/topf.yaml)
[[ -n "${k8s_version}" ]] || {
  echo "kubernetesVersion not found in talos/topf.yaml" >&2
  exit 1
}

cache="${XDG_CACHE_HOME:-${HOME}/.cache}/kubeconform"
mkdir -p "${cache}"

kubeconform_args=(
  -strict
  -skip CustomResourceDefinition
  -summary
  -cache "${cache}"
  -kubernetes-version "${k8s_version}"
  -schema-location default
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

failed=0
max_attempts=3

rendered=$(mktemp)
trap 'rm -f "${rendered}"' EXIT

# The schemas come from raw.githubusercontent.com, which now and then fails or throttles a CI runner:
# kubeconform then stops with "failed downloading schema". Only those runs are retried (the schemas
# fetched meanwhile stay in the cache, so the next attempt asks for less). A real validation error is
# never retried. A failure sets the global "failed" (the script goes on with the other apps).
# Usage: kubeconform_retry <file to feed as stdin> <kubeconform arguments...>
kubeconform_retry() {
  local input=${1}
  shift
  local attempt output status
  for ((attempt = 1; attempt <= max_attempts; attempt++)); do
    status=0
    output=$(kubeconform "${kubeconform_args[@]}" "${@}" <"${input}" 2>&1) || status=${?}
    printf '%s\n' "${output}"
    if ((status == 0)) || ! grep -q 'failed downloading schema' <<<"${output}"; then
      ((status == 0)) || failed=1
      return 0
    fi
    if ((attempt < max_attempts)); then
      echo "schema download failed, retrying (attempt $((attempt + 1)) of ${max_attempts})" >&2
      sleep $((attempt * 5))
    fi
  done
  failed=1
}

check() {
  local name=${1}
  shift
  echo "== ${name}"
  # Render once, so a retry validates the same text without rendering again
  if "${@}" >"${rendered}"; then
    kubeconform_retry "${rendered}" -
  else
    echo "ERROR: rendering ${name} failed" >&2
    failed=1
  fi
}

for dir in kubernetes/infra/*/* kubernetes/apps/*/*; do
  [[ -f "${dir}/app.yaml" ]] || continue
  namespace=$(sed -n 's/^namespace: *\([a-z0-9-]*\).*/\1/p' "${dir}/app.yaml")

  if [[ -f "${dir}/Chart.yaml" ]]; then
    if [[ ! -d "${dir}/charts" ]]; then
      # A fresh machine (CI) has no chart repositories: register the ones the chart depends on
      repo_urls=$(sed -n 's/^ *repository: *\(https[^ ]*\).*/\1/p' "${dir}/Chart.yaml")
      while read -r url; do
        [[ -n "${url}" ]] || continue
        helm repo add --force-update "${url//[^a-zA-Z0-9]/-}" "${url}" >/dev/null
      done <<<"${repo_urls}"
      helm dependency build "${dir}" >/dev/null
    fi
    check "${dir} (helm)" helm template "${dir##*/}" "${dir}" \
      --namespace "${namespace}" --include-crds --kube-version "${k8s_version}"
  elif [[ -f "${dir}/kustomization.yaml" ]]; then
    check "${dir} (kustomize)" kubectl kustomize "${dir}"
  else
    echo "ERROR: ${dir} has an app.yaml but neither Chart.yaml nor kustomization.yaml" >&2
    failed=1
  fi
done

echo "== kubernetes/argocd"
kubeconform_retry /dev/null kubernetes/argocd/root-app.yaml kubernetes/argocd/sets/applications.yaml kubernetes/argocd/projects/*.yaml

exit "${failed}"
