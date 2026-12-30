variable "location" {
  description = "Azure region for the deployment."
  type        = string
  default     = "eastus"
}

variable "app_name" {
  description = "Name used for the app and resource group."
  type        = string
  default     = "image-processing-lab"
}

variable "registry_name" {
  description = "Globally unique Azure Container Registry name (5-50 lowercase letters and digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{5,50}$", var.registry_name))
    error_message = "registry_name must contain 5-50 lowercase letters or digits."
  }
}

variable "image_pusher_object_id" {
  description = "Entra service principal object ID corresponding to ARM_CLIENT_ID."
  type        = string
}

variable "image_tag" {
  description = "Container image tag to deploy."
  type        = string
  default     = "latest"
}

variable "deploy_app" {
  description = "Create the Container App after the image has been pushed."
  type        = bool
  default     = false
}
