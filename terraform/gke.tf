# Hardened GKE Autopilot cluster.
#
# Why Autopilot: Google manages and hardens the nodes — shielded nodes,
# secure boot, no SSH, auto-upgrade/auto-repair, and a restricted PodSecurity
# baseline are on by default. We add the cluster-level controls on top:
# private nodes, Workload Identity, and a locked-down control plane.

resource "google_container_cluster" "autopilot" {
  # The following Checkov rules are written for GKE Standard and are satisfied
  # (or made unsettable) by Autopilot, which manages these controls itself:
  #checkov:skip=CKV_GCP_12:Autopilot enforces network policy via its managed dataplane (Dataplane V2); the Standard-only field is not settable.
  #checkov:skip=CKV_GCP_13:Autopilot disables legacy client-certificate auth by default.
  #checkov:skip=CKV_GCP_69:GKE Metadata Server is implied by Workload Identity (configured below) and managed by Autopilot.
  #checkov:skip=CKV_GCP_61:Subnet flow logs are enabled in network.tf; intra-node visibility is Autopilot-managed.
  #checkov:skip=CKV_GCP_65:Google-Groups RBAC requires a Workspace org; out of scope for this personal project.
  name             = var.cluster_name
  location         = var.region
  enable_autopilot = true

  network    = google_compute_network.vpc.id
  subnetwork = google_compute_subnetwork.subnet.id

  # Release channel = automatic, tested security patching (no stale clusters).
  release_channel {
    channel = "REGULAR"
  }

  # VPC-native networking using the secondary ranges defined on the subnet.
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Private cluster: nodes have NO public IPs. The control plane is private;
  # access is governed by master_authorized_networks below.
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false # public endpoint kept, but firewalled by authorized networks
    master_ipv4_cidr_block  = var.master_ipv4_cidr
  }

  # Only explicitly listed CIDRs can reach the control plane API. Default is
  # an empty list (fully locked down) — add your IP via authorized_networks
  # when you need kubectl against a live cluster.
  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.authorized_networks
      content {
        cidr_block   = cidr_blocks.value.cidr_block
        display_name = cidr_blocks.value.display_name
      }
    }
  }

  # Workload Identity: pods authenticate to GCP APIs as a GCP SA WITHOUT node
  # keys or metadata-server credential theft. The keyless principle, in-cluster.
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Use our minimal node SA (not the over-privileged default compute SA).
  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account = google_service_account.gke_nodes.email
    }
  }

  # Encrypt secrets in etcd with a Cloud KMS key (envelope encryption) instead
  # of only Google-default encryption — defense in depth for k8s Secrets.
  database_encryption {
    state    = "ENCRYPTED"
    key_name = google_kms_crypto_key.etcd.id
  }

  # Tamper-evident audit/security signal from the cluster itself.
  security_posture_config {
    mode               = "BASIC"
    vulnerability_mode = "VULNERABILITY_BASIC"
  }

  # Binary Authorization: the cluster will only run images that meet policy.
  # This is the cluster-side hook that Phase 5 uses to REQUIRE the Cosign
  # signatures produced in Phase 3 — closing the supply-chain loop end to end.
  binary_authorization {
    evaluation_mode = "PROJECT_SINGLETON_POLICY_ENFORCE"
  }

  # Governance labels (cost attribution, ownership, lifecycle).
  resource_labels = {
    project    = "detrisk"
    managed-by = "terraform"
    phase      = "4"
  }

  # Don't let a `terraform destroy` nuke a real cluster by accident.
  deletion_protection = true
}

# --- KMS for etcd application-layer secret encryption -----------------------
resource "google_kms_key_ring" "gke" {
  name     = "${var.cluster_name}-keyring"
  location = var.region
}

resource "google_kms_crypto_key" "etcd" {
  name            = "${var.cluster_name}-etcd-key"
  key_ring        = google_kms_key_ring.gke.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

# Let the GKE service agent use the KMS key for envelope encryption.
data "google_project" "current" {
  project_id = var.project_id
}

resource "google_kms_crypto_key_iam_member" "gke_etcd" {
  crypto_key_id = google_kms_crypto_key.etcd.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:service-${data.google_project.current.number}@container-engine-robot.iam.gserviceaccount.com"
}
