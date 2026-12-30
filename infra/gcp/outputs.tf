output "registry_host" {
  description = "Artifact Registry Docker host used by push-image.ps1."
  value       = "${var.location}-docker.pkg.dev"
}

output "image_repository" {
  description = "Container image repository path."
  value       = "${var.location}-docker.pkg.dev/${var.project_id}/${var.repository_id}/${var.app_name}"
}

output "image_pusher_email" {
  description = "Service account email granted permission to push images."
  value       = var.image_pusher_email
}

output "project_id" {
  description = "Google Cloud project ID used for this deployment."
  value       = var.project_id
}

output "app_url" {
  description = "Public Cloud Run URL; null until deploy_app is true."
  value       = try(google_cloud_run_v2_service.app[0].uri, null)
}
