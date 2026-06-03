variable "project_id" {
  description = "GCP project ID to provision into."
  type        = string
}

variable "region" {
  description = "GCP region for regional resources (GKE Autopilot is regional)."
  type        = string
  default     = "us-central1"
}

variable "cluster_name" {
  description = "Name of the GKE Autopilot cluster."
  type        = string
  default     = "detrisk-autopilot"
}

variable "github_repo" {
  description = "owner/repo allowed to authenticate via Workload Identity Federation."
  type        = string
  default     = "harsh02/detrisk-platform"
}

variable "master_ipv4_cidr" {
  description = "CIDR for the private GKE control plane (must not overlap other ranges)."
  type        = string
  default     = "172.16.0.0/28"
}

variable "authorized_networks" {
  description = "CIDR blocks allowed to reach the cluster control plane. Default is none (locked down); add your IP to use kubectl against a real cluster."
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  default = []
}
