variable "aws_region" {
  description = "AWS region for the registry and App Runner service."
  type        = string
  default     = "us-east-1"
}

variable "app_name" {
  description = "Name used for the app and ECR repository."
  type        = string
  default     = "image-processing-lab"
}

variable "image_tag" {
  description = "Container image tag to deploy."
  type        = string
  default     = "latest"
}

variable "deploy_app" {
  description = "Create the App Runner service after the image has been pushed."
  type        = bool
  default     = false
}
