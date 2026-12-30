variable "project_id" {
  description = "Google Cloud project ID."
  type        = string
}

variable "location" {
  description = "Google Cloud region for Artifact Registry and Cloud Run."
  type        = string
  default     = "us-central1"
}

variable "app_name" {
  description = "Name used for the Cloud Run service and image."
  type        = string
  default     = "image-processing-lab"
}

variable "repository_id" {
  description = "Artifact Registry Docker repository ID."
  type        = string
  default     = "image-processing-lab"
}

variable "image_pusher_email" {
  description = "Service account email allowed to push images."
  type        = string
}

variable "image_tag" {
  description = "Container image tag to deploy."
  type        = string
  default     = "latest"
}

variable "deploy_app" {
  description = "Create the Cloud Run service after the image has been pushed."
  type        = bool
  default     = false
}
