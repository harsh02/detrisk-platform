# detrisk-platform

Infrastructure-as-code and GitOps platform for [DetRisk](https://github.com/harsh02/Deterministic-risk-assessment). This is the **deployment/runtime half** of the security pipeline — the app repo produces a signed, attested container; this repo defines *where and how it runs securely*.

Kept deliberately separate from the application repo: app code and deployment config have different change cadences, reviewers, and blast radius. Separating them is the GitOps norm and a security control in its own right (a compromise of one repo isn't a compromise of both).

## What's here

| Path | Purpose |
|------|---------|
| `terraform/` | GKE Autopilot cluster, Workload Identity Federation, least-privilege IAM, VPC/networking, KMS — all security-hardened |
| `.github/workflows/iac.yml` | IaC pipeline: `fmt` → `validate` → **Checkov** (SARIF) → `terraform plan` via keyless WIF |
| `policy/terraform/` | Conftest/Rego policy enforcing workflow hardening (SHA-pinned actions, least-privilege) |
| `k8s/` | Local `kind` cluster config (deploy target for Phases 5–7) |

## Security highlights

- **Keyless cloud auth (Workload Identity Federation).** GitHub Actions authenticates to GCP via short-lived OIDC tokens — *no service-account JSON keys are ever created or stored*. The trust policy is pinned to this repo and owner.
- **Least privilege + separation of duties.** Distinct service accounts for the CI deployer vs. the cluster's node runtime, each granted only the roles it needs (no default over-privileged compute SA).
- **Hardened GKE Autopilot.** Private nodes (no public IPs), Workload Identity, locked-down control plane (authorized networks), KMS envelope encryption for etcd secrets, Binary Authorization (only policy-approved/signed images run), security posture dashboard, deletion protection.
- **IaC scanning in CI.** Checkov gates every change; findings are triaged (real fixes applied, false positives documented with justified `checkov:skip`).
- **State as a secret.** Terraform state lives in a versioned, encrypted GCS bucket — never committed.

## Status

Terraform is **written, validated, and Checkov-clean (0 failures)** but **not yet applied** — no live cloud cost. Phases 5–7 run against the local `kind` cluster. Apply to real GKE is a later, optional step (see `terraform/README.md`).

## Local cluster

```bash
kind create cluster --config k8s/kind-cluster.yaml
kubectl config use-context kind-detrisk
```
