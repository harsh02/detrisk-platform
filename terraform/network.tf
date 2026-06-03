# Dedicated VPC for the cluster. A custom network (not the default) lets us
# control subnets, secondary ranges, and firewall posture explicitly — the
# default network is too permissive for anything but throwaway work.

resource "google_compute_network" "vpc" {
  name                    = "${var.cluster_name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "subnet" {
  name          = "${var.cluster_name}-subnet"
  region        = var.region
  network       = google_compute_network.vpc.id
  ip_cidr_range = "10.10.0.0/20"

  # Secondary ranges for GKE pods and services (VPC-native / alias IPs).
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.20.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.30.0.0/20"
  }

  # Flow logs = network forensics/visibility (detect/investigate odd traffic).
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }

  # Required for private nodes to reach Google APIs without public IPs.
  private_ip_google_access = true
}

# Cloud Router + NAT: private nodes (no public IPs) still need egress for
# image pulls / updates. NAT gives controlled outbound without inbound exposure.
resource "google_compute_router" "router" {
  name    = "${var.cluster_name}-router"
  region  = var.region
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.cluster_name}-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# Explicit firewall posture instead of relying on implied/default rules.
# Default-deny is the implicit baseline in a custom VPC; we add a narrow allow
# for intra-VPC traffic (pods/nodes/services) and nothing inbound from the
# internet (the private cluster + authorized-networks handle control-plane access).
resource "google_compute_firewall" "allow_internal" {
  name      = "${var.cluster_name}-allow-internal"
  network   = google_compute_network.vpc.id
  direction = "INGRESS"
  priority  = 1000

  source_ranges = [
    "10.10.0.0/20", # nodes subnet
    "10.20.0.0/16", # pods
    "10.30.0.0/20", # services
  ]

  allow {
    protocol = "tcp"
  }
  allow {
    protocol = "udp"
  }
  allow {
    protocol = "icmp"
  }
}

# Explicit lowest-priority deny for all other ingress, with logging so denied
# attempts are visible (detection signal).
resource "google_compute_firewall" "deny_all_ingress" {
  name      = "${var.cluster_name}-deny-all-ingress"
  network   = google_compute_network.vpc.id
  direction = "INGRESS"
  priority  = 65534

  source_ranges = ["0.0.0.0/0"]

  deny {
    protocol = "all"
  }

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}
