# Terraform — DetRisk GKE platform

Security-hardened GCP infrastructure: GKE Autopilot, Workload Identity Federation, least-privilege IAM, private networking, and KMS.

## Status: validated, not applied

This config is `terraform validate`-clean and Checkov-clean (0 failures, 6 documented skips). It has **not** been applied — applying creates billable resources (GKE, KMS). The CI `terraform-plan` job stays dormant until the `GCP_*` repo variables are set.

## One-time bootstrap (when you're ready to apply)

State is stored remotely in GCS, but the bucket can't store the state for its
own creation — so create it once, out-of-band:

```bash
# 1. Auth + project
gcloud auth login
gcloud config set project <PROJECT_ID>

# 2. Enable APIs
gcloud services enable container.googleapis.com compute.googleapis.com \
  iam.googleapis.com cloudkms.googleapis.com cloudresourcemanager.googleapis.com \
  binaryauthorization.googleapis.com

# 3. Create the versioned, encrypted state bucket
gsutil mb -l us-central1 gs://<PROJECT_ID>-tf-state
gsutil versioning set on gs://<PROJECT_ID>-tf-state

# 4. Init against it
terraform init -backend-config="bucket=<PROJECT_ID>-tf-state"
```

## Plan / apply

```bash
cp terraform.tfvars.example terraform.tfvars   # fill in project_id
terraform plan
terraform apply        # creates billable resources
```

## Wiring CI to GCP (keyless)

After the first apply, read the outputs and set them as **repo variables**
(not secrets — they're not sensitive) so the `terraform-plan` CI job activates:

```bash
terraform output workload_identity_provider   # -> GCP_WIF_PROVIDER
terraform output ci_deployer_sa_email         # -> GCP_DEPLOYER_SA
# also set GCP_PROJECT_ID and GCP_TF_STATE_BUCKET
```

## Teardown

```bash
terraform destroy   # note: cluster + KMS key have deletion protection;
                    # remove those guards intentionally before destroying.
```
