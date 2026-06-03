output "cluster_name" {
  description = "GKE cluster name."
  value       = google_container_cluster.autopilot.name
}

output "cluster_endpoint" {
  description = "GKE control-plane endpoint."
  value       = google_container_cluster.autopilot.endpoint
  sensitive   = true
}

output "workload_identity_provider" {
  description = "Full WIF provider resource name — used as the GitHub Actions OIDC audience."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "ci_deployer_sa_email" {
  description = "Email of the CI deployer service account GitHub impersonates."
  value       = google_service_account.ci_deployer.email
}
