#!/usr/bin/env bash
# Checks our pod policies (kubernetes/infra/system/policies) against Kubernetes PodSecurity.
# It sends test pods to the API server as server-side dry runs into the empty `policy-test`
# namespace, nothing is ever created. That namespace only warns, so one dry run returns the
# PodSecurity verdict for "baseline" and the verdicts of the policies `pod-baseline` and
# `homelab-conventions` side by side.
#   - For every baseline case, PodSecurity and `pod-baseline` must give the same verdict.
#   - For every convention case, `homelab-conventions` must flag the pod and baseline must not.
#   - The good pod must be flagged by nobody.
# Usage: scripts/test-pod-policy.sh        (exit code 1 if any verdict differs)
set -euo pipefail

command -v jq >/dev/null || {
  echo "jq is required" >&2
  exit 2
}
namespace=policy-test
kubectl get ns "${namespace}" >/dev/null

# A pod that follows baseline and the conventions. Each case changes one thing.
good='{"apiVersion":"v1","kind":"Pod","metadata":{"name":"policy-test"},
"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":1000,"seccompProfile":{"type":"RuntimeDefault"}},
"containers":[{"name":"c","image":"busybox:1.37.0","command":["sleep","1"],
"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}},
"resources":{"limits":{"memory":"16Mi"}}}]}}'

failures=0
printf '%-38s %-9s %-9s %-11s %s\n' CASE PSA pod-base conventions RESULT

# run_case <kind> <name> <jq filter>
#   kind: base (baseline case, PodSecurity and pod-baseline must agree), conv (convention case) or good
run_case() {
  local kind=$1 name=$2 filter=$3 pod out detail psa=no pb=no conv=no result=OK
  pod=$(jq -c "${filter}" <<<"${good}")
  out=$(kubectl -n "${namespace}" create --dry-run=server -f - <<<"${pod}" 2>&1 || true)
  if grep -q 'unknown field\|is invalid\|Invalid value\|Unsupported value' <<<"${out}" && ! grep -q 'Warning' <<<"${out}"; then
    detail=$(head -c 90 <<<"${out}" || true)
    printf '%-38s %s\n' "${name}" "SKIPPED (the API server rejects this pod before any policy: ${detail//$'\n'/ })"
    return
  fi
  grep -q 'PodSecurity "baseline' <<<"${out}" && psa=yes
  grep -q "ValidatingAdmissionPolicy 'pod-baseline'" <<<"${out}" && pb=yes
  grep -q "ValidatingAdmissionPolicy 'homelab-conventions'" <<<"${out}" && conv=yes
  case "${kind}" in
    base) [[ "${psa}" == "${pb}" ]] || result="DIFFERENT" ;;
    conv) [[ "${conv}" == yes && "${psa}" == no && "${pb}" == no ]] || result="UNEXPECTED" ;;
    good) [[ "${psa}${pb}${conv}" == nonono ]] || result="UNEXPECTED" ;;
    *)
      echo "unknown case kind: ${kind}" >&2
      exit 2
      ;;
  esac
  [[ "${result}" == OK ]] || {
    failures=$((failures + 1))
    printf '%s\n' "${out}" | sed 's/^/      /' >&2
  }
  printf '%-38s %-9s %-9s %-11s %s\n' "${name}" "${psa}" "${pb}" "${conv}" "${result}"
}

run_case good "good pod (nobody may flag it)" '.'

# Baseline: PodSecurity and pod-baseline must agree.
run_case base "hostNetwork" '.spec.hostNetwork=true'
run_case base "hostPID" '.spec.hostPID=true'
run_case base "hostIPC" '.spec.hostIPC=true'
run_case base "privileged container" '.spec.containers[0].securityContext |= (.privileged=true | .allowPrivilegeEscalation=true | del(.capabilities))'
run_case base "privileged init container" '.spec.initContainers=[.spec.containers[0]|.name="i"|.securityContext |= (.privileged=true | .allowPrivilegeEscalation=true | del(.capabilities))]'
run_case base "add capability SYS_ADMIN" '.spec.containers[0].securityContext.capabilities.add=["SYS_ADMIN"]'
run_case base "add capability NET_BIND_SERVICE (ok)" '.spec.containers[0].securityContext.capabilities.add=["NET_BIND_SERVICE"]'
run_case base "hostPath volume" '.spec.volumes=[{"name":"h","hostPath":{"path":"/etc"}}]'
run_case base "hostPort" '.spec.containers[0].ports=[{"containerPort":80,"hostPort":8080}]'
run_case base "probe with a host" '.spec.containers[0].livenessProbe={"httpGet":{"host":"example.com","port":80}}'
run_case base "AppArmor Unconfined (field)" '.spec.securityContext.appArmorProfile={"type":"Unconfined"}'
run_case base "AppArmor Unconfined (annotation)" '.metadata.annotations={"container.apparmor.security.beta.kubernetes.io/c":"unconfined"}'
run_case base "SELinux type spc_t" '.spec.securityContext.seLinuxOptions={"type":"spc_t"}'
run_case base "SELinux type container_t (ok)" '.spec.securityContext.seLinuxOptions={"type":"container_t"}'
run_case base "SELinux user set" '.spec.securityContext.seLinuxOptions={"user":"u"}'
run_case base "procMount Unmasked, user namespace (ok)" '.spec.hostUsers=false|.spec.containers[0].securityContext.procMount="Unmasked"'
run_case base "seccomp Unconfined (pod)" '.spec.securityContext.seccompProfile={"type":"Unconfined"}'
run_case base "seccomp Unconfined (container)" '.spec.containers[0].securityContext.seccompProfile={"type":"Unconfined"}'
run_case base "unsafe sysctl" '.spec.securityContext.sysctls=[{"name":"kernel.msgmax","value":"65536"}]'
run_case base "safe sysctl (ok)" '.spec.securityContext.sysctls=[{"name":"net.ipv4.ip_local_port_range","value":"32768 60999"}]'
run_case base "windows hostProcess" '.spec.hostNetwork=true|.spec.securityContext.windowsOptions={"hostProcess":true,"runAsUserName":"NT AUTHORITY\\SYSTEM"}'

# Conventions: baseline is happy, homelab-conventions must flag the pod.
run_case conv "no runAsNonRoot" 'del(.spec.securityContext.runAsNonRoot)'
run_case conv "no allowPrivilegeEscalation=false" 'del(.spec.containers[0].securityContext.allowPrivilegeEscalation)'
run_case conv "no drop ALL" 'del(.spec.containers[0].securityContext.capabilities)'
run_case conv "no seccomp RuntimeDefault" 'del(.spec.securityContext.seccompProfile)'
run_case conv "no memory limit" 'del(.spec.containers[0].resources)'
run_case conv "image :latest" '.spec.containers[0].image="busybox:latest"'
run_case conv "image without a tag" '.spec.containers[0].image="busybox"'

echo
if [[ "${failures}" -eq 0 ]]; then
  echo "All verdicts as expected."
else
  echo "${failures} case(s) with an unexpected verdict, see above." >&2
  exit 1
fi
