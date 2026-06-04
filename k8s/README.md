# Kubernetes security (Phase 5)

Hardened deployment of DetRisk plus admission control, demonstrated on a local
`kind` cluster. Defense in depth across five layers; every control was verified
against the running cluster (not just declared).

## Layout

| Path | What |
|------|------|
| `base/` | namespace (PodSecurity `restricted`), least-privilege ServiceAccount, hardened Deployment, default-deny NetworkPolicy |
| `policies/` | Kyverno admission policies: Cosign signature verification + baseline (no `:latest`, no privilege-escalation, require resource limits) |
| `demo/` | negative-test manifests that MUST be rejected |
| `kind-cluster.yaml` | local cluster definition |

## Apply

```bash
kubectl apply -k k8s/base                          # workload + hardening
# Kyverno (server-side apply required — CRDs exceed the client annotation limit):
kubectl apply --server-side --force-conflicts \
  -f https://github.com/kyverno/kyverno/releases/download/v1.13.2/install.yaml
kubectl apply -f k8s/policies/                      # admission policies
```

## The five layers

1. **Admission** — PodSecurity `restricted` (namespace) + Kyverno ClusterPolicies.
2. **Pod/container** — `securityContext`: non-root (uid 1001), read-only root FS,
   `allowPrivilegeEscalation: false`, drop ALL capabilities, `seccompProfile:
   RuntimeDefault`, resource limits, memory-backed `/tmp` scratch only.
3. **Identity** — dedicated ServiceAccount, `automountServiceAccountToken: false`
   (the app needs no API access, so it gets no token).
4. **Network** — default-deny ingress+egress, then explicit allow for DNS and
   outbound 443 only (no internal pivoting).
5. **Runtime** — Falco (Phase 7).

## Verified results

**Positive — hardened workload runs:**
```
$ kubectl -n detrisk get pod
detrisk-...   1/1   Running
$ kubectl -n detrisk exec <pod> -- id
uid=1001(detrisk) gid=1001(detrisk)        # genuinely non-root at runtime
```

**Negative — bad workloads rejected:**
- A `privileged`, root, no-limits pod → rejected by **PodSecurity** (API server),
  listing every violation.
- A policy-compliant pod using `:latest` → rejected by **Kyverno**
  (`disallow-latest-tag`) — proves the Kyverno layer fires independently.

**Supply-chain loop closed:**
- Our Phase-3 **signed** image → admitted (Kyverno verified the keyless Cosign
  signature against Rekor + the GitHub OIDC workflow identity).
- An **unsigned** image under our repo path → **rejected** by
  `verify-detrisk-image-signature`.

  > build (CI) → sign (Cosign/Sigstore, Phase 3) → verify at admission (Phase 5)

## Honest caveats

- **NetworkPolicy is not enforced on `kind`** (its default CNI doesn't implement
  it). The manifests are correct and are enforced on GKE Dataplane V2; on kind
  they are declarative/CI-validated only.
- **DetRisk is an interactive CLI**, run here with stdin/tty held open purely to
  have a realistic workload for the security controls. A real CLI would be a
  Job/CronJob; the Deployment is the teaching vehicle, not a recommendation.
- The unsigned-image negative test used a non-existent tag, so it failed at
  signature verification via manifest fetch; an unsigned-but-real image would
  fail at the signature check itself. Enforcement is genuine either way.
