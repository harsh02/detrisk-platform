# ---------------------------------------------------------------------------
# Identity & access. Two ideas here, both core cloud-security topics:
#
# 1. Workload Identity Federation (WIF): GitHub Actions authenticates to GCP
#    via short-lived OIDC tokens — NO service-account JSON keys ever created,
#    downloaded, or stored as secrets. Same keyless principle as Cosign.
#
# 2. Least privilege + separation of duties: the cluster's runtime node SA is
#    distinct from the CI deploy identity, and each gets only the roles it needs.
# ---------------------------------------------------------------------------

# --- Workload Identity Federation: GitHub OIDC -> GCP -----------------------
resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github-pool"
  display_name              = "GitHub Actions pool"
  description               = "Federated identities for GitHub Actions (keyless)."
}

resource "google_iam_workload_identity_pool_provider" "github" {
  # checkov:skip=CKV_GCP_125:Trust policy IS restricted — attribute_condition pins
  # both repository_owner and the full repository (see below). The rule's matcher
  # can't parse the condition through the heredoc+interpolation, so this is a
  # scanner limitation, not a missing control; our condition exceeds the minimum.
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub OIDC provider"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  attribute_mapping = {
    "google.subject"             = "assertion.sub"
    "attribute.repository"       = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
  }

  # Critical hardening: only tokens from OUR repo, under OUR owner, may use this
  # provider. Anchoring on repository_owner as well as the full repository name
  # is defense in depth — without a tight condition, any GitHub repo's workflow
  # could request tokens from this pool.
  attribute_condition = <<-EOT
    assertion.repository_owner == '${split("/", var.github_repo)[0]}' &&
    assertion.repository == '${var.github_repo}'
  EOT
}

# --- CI deploy service account (impersonated by GitHub via WIF) -------------
resource "google_service_account" "ci_deployer" {
  account_id   = "detrisk-ci-deployer"
  display_name = "DetRisk CI deployer (WIF, no keys)"
}

# Allow the federated GitHub identity to impersonate the deployer SA, scoped
# to our repository only.
resource "google_service_account_iam_member" "ci_wif_binding" {
  service_account_id = google_service_account.ci_deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repo}"
}

# Deployer permissions — scoped to deploying to GKE, not project ownership.
resource "google_project_iam_member" "ci_gke_developer" {
  project = var.project_id
  role    = "roles/container.developer"
  member  = "serviceAccount:${google_service_account.ci_deployer.email}"
}

# --- GKE node runtime service account ---------------------------------------
# Dedicated, minimal SA for the nodes (NOT the default compute SA, which is
# over-privileged). Gets only logging/monitoring/artifact-pull.
resource "google_service_account" "gke_nodes" {
  account_id   = "detrisk-gke-nodes"
  display_name = "DetRisk GKE node runtime SA"
}

resource "google_project_iam_member" "nodes_log_write" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}

resource "google_project_iam_member" "nodes_metric_write" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}

resource "google_project_iam_member" "nodes_artifact_reader" {
  project = var.project_id
  role    = "roles/artifactregistry.reader"
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}
