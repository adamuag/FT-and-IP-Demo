output "registry_url" {
  description = "ECR repository URL used by push-image.ps1."
  value       = aws_ecr_repository.app.repository_url
}

output "aws_region" {
  description = "AWS region used for the deployment."
  value       = var.aws_region
}

output "app_url" {
  description = "Public App Runner URL; null until deploy_app is true."
  value       = try("https://${aws_apprunner_service.app[0].service_url}", null)
}
