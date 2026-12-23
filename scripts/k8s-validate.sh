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

check() {
  local name=${1}
  shift
  echo "== ${name}"
  "${@}" | kubeconform "${kubeconform_args[@]}" - || failed=1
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
kubeconform "${kubeconform_args[@]}" kubernetes/argocd/root-app.yaml kubernetes/argocd/sets/applications.yaml || failed=1

exit "${failed}"
