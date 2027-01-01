# Network and cluster policies

Review of 2026-12-18. It comes from a read-only survey of the running cluster. Nothing in the proposals is implemented or tested yet, the last section lists what is not validated.

## Current state

- **Network policies:** section B below lists the namespaces that are done. The chart of Argo CD also ships 6 plain ingress-only `NetworkPolicy` objects, policies add up. Left: `kube-system` and the node firewall. This list is the state of 2026-12-18 and was not rewritten after each step.
- **Cilium:** policy enforcement is on (`default` mode), Hubble is enabled, the host firewall is off.
- **Pod security:** Talos applies PodSecurity `baseline` cluster-wide (seen when the `/dev/dri` hostPath was refused in `media`). Only three namespaces carry explicit labels: `intel-gpu-plugin` (privileged), `openebs` (privileged), `kubelet-serving-cert-approver` (restricted).
- **Quotas:** no `ResourceQuota`, no `LimitRange`. The only admission policies are the two from the Gateway API CRDs.
- **RBAC:** the only `cluster-admin` binding is the group `system:masters` (the temporary admin kubeconfig).
- **Argo CD:** projects `infra` and `apps` (since 2027-01-01, see section B) and a locked `default` project. Before that there was a single `default` project that allowed any repo, any namespace and any cluster resource. The UI is a ClusterIP service, not exposed.
- **Exposure:** two LoadBalancer IPs, `10.0.0.200` (Gateway, ports 80 and 443) and `10.0.0.205` (qBittorrent peer, 6881).
- **Talos:** no ingress firewall in `talos/`.

Expected and fine: Cilium runs privileged with host access, the control plane and the Intel GPU plugin use hostPaths.

## Findings

| # | Finding | Why it matters |
|---|---|---|
| 1 | No network policy for the apps | A compromised media app can reach the NAS, the router, the Talos API and the kubelet |
| 2 | Apps are served over plain HTTP too: the routes attach to both Gateway listeners, `http://qbittorrent.k8s.ghiot.ca` answers 200 | Credentials and API keys can cross the LAN in clear text |
| 3 | All five media pods mount a ServiceAccount token they never use | Needless credential inside every pod |
| 4 | PodSecurity relies on the Talos default, not on labels in the repo | The policy is invisible in Git and could change with a Talos upgrade |
| 5 | No memory limits on Argo CD, Cilium and Hubble, no quota or LimitRange | One bad deploy can OOM the only node |
| 6 | ~~Argo CD `default` project allows everything~~ Fixed 2027-01-01 (PR #88) | A bad or malicious commit can create any cluster resource |
| 7 | Talos API (50000), kubelet (10250) and the Kubernetes API (6443) are open to the whole LAN | Protected by mTLS only |
| 8 | ~~Jellyfin has a writable root filesystem and no `runAsNonRoot`~~ Fixed 2026-12-23 (PR #54) | Did not follow the repo convention |
| 9 | The cluster does not enforce the conventions in AGENTS.md | They hold only as long as every manifest is written correctly |
| 10 | qBittorrent has no authentication from the LAN | Accepted for now (decision of 2026-12-18) |

Images are pinned by tag, and the four arr images also by digest. That matches the convention.

## Proposals

### A. Network policies for `media` (Cilium)

Use `CiliumNetworkPolicy`, not plain `NetworkPolicy`: only Cilium can name the Gateway (the `ingress` entity), the outside world and the API server.

Default deny in both directions, then allow only this:

| App | Ingress | Egress |
|---|---|---|
| all | | DNS to `kube-dns` (53 UDP and TCP) |
| Jellyfin | Gateway to 8096, Sonarr and Radarr to 8096 | HTTPS to the internet (metadata) |
| qBittorrent | Gateway to 8080, Sonarr and Radarr to 8080, the world to 6881 TCP and UDP | any port to the internet, **not** to private ranges |
| Prowlarr | Gateway to 9696, Sonarr and Radarr to 9696 | HTTP and HTTPS to the internet, Sonarr 8989, Radarr 7878 |
| Sonarr | Gateway to 8989, Prowlarr to 8989, Configarr to 8989 | qBittorrent 8080, Prowlarr 9696, Jellyfin 8096, HTTP and HTTPS to the internet |
| Radarr | Gateway to 7878, Prowlarr to 7878, Configarr to 7878 | qBittorrent 8080, Prowlarr 9696, Jellyfin 8096, HTTP and HTTPS to the internet |
| Configarr (CronJob, pod label `app=configarr`) | nothing | Sonarr 8989, Radarr 7878, HTTPS to the internet |

Notes:

- **NFS needs no rule.** The node mounts it for the pod, the pod never talks to the NAS.
- **"The internet" must exclude the LAN.** `world` includes `10.0.0.x`. Use `toCIDRSet` with `0.0.0.0/0` and an `except` list for `10.0.0.0/8`, `172.16.0.0/12` and `192.168.0.0/16`. That also blocks the NAS and the router.
- **Probes** from the kubelet are allowed by Cilium by default.

Rollout without breaking the apps: Hubble is already on, so apply the policies in audit mode first, watch `hubble observe -n media` for would-be drops, fix, then enforce. Audit mode is set per pod, without touching the Cilium chart: `cilium-dbg endpoint config <id> PolicyAuditMode=enable` in the agent pod, set before the policy is applied. The setting belongs to the pod's endpoint, so a restarted or new pod (for example each Configarr run) starts enforced. Hubble then marks would-be denials `AUDITED`, stream them with `hubble observe --verdict AUDIT --follow`. Policies applied by hand must go in the right namespace (`kubectl -n media apply`), and Argo CD does not prune them while they are not in Git.

Audit run on 2026-12-25: every UI through the Gateway, all app to app calls, Configarr, Jellyfin and Prowlarr internet calls and the BitTorrent traffic produced no audited flow. Only the deliberate controls (Sonarr to the NAS, Jellyfin to Radarr) were audited.

After enforcing, check: every UI through the Gateway, the "Test" button for qBittorrent in Sonarr and Radarr, indexer sync from Prowlarr, metadata refresh in Jellyfin, qBittorrent still `connected`, and that `curl 10.0.0.1` and `curl 10.0.0.250` from a media pod time out.

### B. Network policies for the other namespaces (after `media`)

| Namespace | Needs |
|---|---|
| `intel-gpu-plugin` | nothing: deny all, it only uses hostPath sockets. Done 2026-12-26 |
| `cert-manager` | One policy per component (controller, webhook, cainjector): API server, DNS, HTTPS to Let's Encrypt and the Cloudflare API, port 53 to the internet for the DNS-01 self check; the webhook receives from the API server on 10250. Audited 2026-12-28, enforced the same day, see the DNS note below |
| `openebs`, `kubelet-serving-cert-approver` | API server only (no DNS: both reach it by IP, the audit showed no lookup, the approver source has none). Done 2026-12-26 |
| `argocd` | One policy per component (7, with the redis-secret-init hook Job): API server, repo-server 8081, Redis 6379, DNS, HTTPS to the internet for the repo-server (GitHub, Helm repositories) and the notifications controller (Slack), the Gateway to the server on 8080. Dex disabled (no SSO). Audited and enforced 2026-12-29 |
| `kube-system` (Sealed Secrets, Metrics Server) | leave for last: Cilium and CoreDNS live there, a mistake cuts the cluster. Moving the two apps to their own namespaces would also put them under PodSecurity, `kube-system` is exempt |

**DNS note (cert-manager, 2026-12-28):** DNS filtering or redirection on the server network breaks the DNS-01 self check. cert-manager asks Cloudflare's authoritative nameservers directly on port 53. A filter that answers port 53 itself (seen on 2026-12-25: a query to an address with no DNS server got an answer, and the SOA TTL counted down) caches the first empty answer, so issuance stalls with "DNS record not yet propagated" and the TXT record never shows. Test from a pod, not from a laptop on another network: `nslookup example.com 203.0.113.5` must time out. After the filter was removed from the server network a staging certificate was issued in about 80 seconds.

### C. Node firewall

Talos ingress firewall (`NetworkDefaultActionConfig` and `NetworkRuleConfig`): block by default and allow the Talos API, kubelet and Kubernetes API from `10.0.0.0/24` only (and the Tailscale range once it exists). Do it last. A wrong rule locks you out of the node and recovery means reinstalling from the USB key. Also check that the Gateway ports (80, 443) and the peer port (6881) keep working, because Cilium handles them before the normal firewall chain and I could not confirm the order.

### D. Kubernetes-level policies

1. **HTTP to HTTPS:** add `sectionName: lan-tls` to the app routes and one redirect route (301) on the `lan-plain` listener (the Gateway listeners are named `lan-plain` and `lan-tls` on purpose, they are our own labels, not protocol names). Done in the repo 2026-12-23 (`kubernetes/infra/network/gateway/http-redirect.yaml`, `sectionName: lan-tls` on the five media routes and the Argo CD route), tested the same day, see PLAN_DONE.
2. **PodSecurity labels in Git:** `media`, `argocd`, `cert-manager`, `gateway` with `enforce: baseline` and `warn` and `audit: restricted`, then all four moved to `enforce: restricted` (`media` 2026-12-25, the others 2026-12-26). Written 2026-12-23 in `kubernetes/infra/system/namespaces/` (one app that owns the four Namespace objects, with `Prune=false` and `Delete=false`). A server-side dry run showed that `argocd`, `cert-manager` and `gateway` already pass `restricted`, `media` fails it only on the inline NFS volumes and on Jellyfin (`runAsNonRoot`). Replace the inline NFS volumes with one PV and PVC so `media` can enforce `restricted` (it refuses inline NFS volumes, PVCs are allowed).
3. **Hardening:** `automountServiceAccountToken: false` on the media pods. Jellyfin: `runAsNonRoot`, read-only root filesystem with `emptyDir` for `/cache` and `/tmp`.
4. **Resources:** memory limits for Argo CD, Cilium and Hubble in their Helm values, a `LimitRange` with a default memory limit and a `ResourceQuota` in `media`.
5. **Admission policy as code** (first version written 2026-12-23 in `kubernetes/infra/system/policies/`: `pod-baseline` is the Kubernetes baseline standard as CEL rules, `homelab-conventions` is the AGENTS.md list, both `Warn` and `Audit` first, then `Deny` on 2027-01-01 (the `policy-test` namespace keeps `Warn` and `Audit` through its own `-test` bindings), tested with `task test:pod-policy`, see PLAN_TODO for the status): `ValidatingAdmissionPolicy` (built into Kubernetes, no extra component) for the conventions in AGENTS.md: `runAsNonRoot`, drop ALL, seccomp `RuntimeDefault`, memory limit, no `:latest`, no privileged, hostPath only from an allow-list. Started with `Warn` and `Audit`, then `Deny`. Kyverno only if mutation or image signature checks are needed later.
6. **Argo CD:** AppProjects `infra` and `apps` with a fixed list of destination namespaces and allowed cluster resources, set by the ApplicationSet. Lock the `default` project (no destinations). Done 2027-01-01 (PR #88, `kubernetes/argocd/projects/`). `anonymous.enabled` is off (checked 2026-12-23: not set in `argocd-cm`, an unauthenticated `GET /api/v1/applications` returns 401).
7. **Secrets at rest:** checked 2026-12-23: the Kubernetes API server runs with `--encryption-provider-config`, the file lists a `secretbox` provider for `secrets` and no `identity` fallback. Not checked: that existing Secrets were actually rewritten encrypted in etcd (it applies at write time, the cluster was built with it from the start).
8. **Later:** Renovate `pinDigests`, image signature verification (cosign), Trivy Operator, Tetragon (already in the ideas list).

## Suggested order

1. Quick wins: HTTP redirect, no ServiceAccount token on media pods, PodSecurity labels in `warn` mode, memory limits, `LimitRange`.
2. `media` network policies: audit mode, then enforce.
3. NFS through PV and PVC, `media` on `restricted` (done 2026-12-25).
4. Network policies for the other namespaces.
5. Admission policies in warn mode, then deny.
6. Argo CD projects.
7. Talos ingress firewall.
8. Later items.

## Not validated

All proposals above. In particular:

- the Gateway traffic is matched by the `ingress` entity
- external peers on 6881 arrive as `world` with `externalTrafficPolicy: Local`
- the Cilium audit-mode command
- the exact ports each arr app needs (check with Hubble before enforcing)
- how the Talos firewall interacts with the Cilium LoadBalancer ports
- the ValidatingAdmissionPolicy expressions
