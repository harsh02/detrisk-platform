# Provider + backend configuration.
#
# State lives in a GCS bucket (remote, versioned, encrypted) — never on a
# laptop. Terraform state holds sensitive values in plaintext, so treating it
# as a secret store is a core IaC-security practice.
#
# NOTE: the bucket must exist before `terraform init`. It is created once,
# out-of-band (see terraform/README), to avoid the chicken-and-egg of storing
# state for the very bucket that holds state.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    # bucket is supplied at init time:
    #   terraform init -backend-config="bucket=<your-tf-state-bucket>"
    prefix = "detrisk/gke"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
