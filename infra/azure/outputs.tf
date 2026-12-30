output "registry_name" {
  description = "Azure Container Registry name used by push-image.ps1."
  value       = azurerm_container_registry.app.name
}

output "registry_login_server" {
  description = "Azure Container Registry login server."
  value       = azurerm_container_registry.app.login_server
}

output "image_repository" {
  description = "Container image repository path."
  value       = "${azurerm_container_registry.app.login_server}/${var.app_name}"
}

output "app_url" {
  description = "Public Container App URL; null until deploy_app is true."
  value       = try("https://${azurerm_container_app.app[0].latest_revision_fqdn}", null)
}
