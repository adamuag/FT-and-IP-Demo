# Cloud deployment

This directory contains independent Terraform deployments for AWS, Azure, and
Google Cloud. Choose one provider directory; each stack creates its own
container registry and publicly reachable Streamlit service. Terraform does not
build or publish the Docker image, so use the matching `push-image.ps1` script.

## Requirements

- Terraform 1.5 or later
- Docker
- The matching cloud CLI: AWS CLI, Azure CLI, or Google Cloud CLI
- Credentials supplied through environment variables (never put credentials in
  Terraform files or committed `.tfvars` files)

The app is exposed publicly on port 8501. Cloud resources can incur charges.
Review `terraform plan` before applying, and run `terraform destroy` in the
provider directory when the deployment is no longer needed.

## Deploy

Run these commands from the repository root in PowerShell, replacing `aws` with
`azure` or `gcp` for the provider you are deploying. Set the provider variables
listed below in the same PowerShell session first.

```powershell
Set-Location infra\aws
terraform init
$env:TF_VAR_image_tag = "v1"
terraform plan -var="deploy_app=false"
terraform apply -var="deploy_app=false"
.\push-image.ps1 -Tag $env:TF_VAR_image_tag
terraform plan -var="deploy_app=true"
terraform apply -var="deploy_app=true"
terraform output -raw app_url
```

The first apply provisions the registry and its access configuration without
starting the app. The script builds the repository's root `Dockerfile` and
pushes the selected tag. The second apply deploys the image. Use a new image tag
for each release, push it, then apply again with `deploy_app=true`.

### AWS

Set `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and, for temporary
credentials, `AWS_SESSION_TOKEN`. Also set `TF_VAR_aws_region` if you do not
want the default `us-east-1`. The AWS identity needs permissions to manage
ECR, IAM, and App Runner, and to push images to the created ECR repository.

### Azure

Set `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID`, and
`ARM_SUBSCRIPTION_ID`. Also set:

- `TF_VAR_registry_name` to a globally unique 5-50 character lowercase
  alphanumeric name for Azure Container Registry.
- `TF_VAR_image_pusher_object_id` to the Entra service principal object ID
  corresponding to `ARM_CLIENT_ID`; Terraform grants it the `AcrPush` role.
- Optionally, `TF_VAR_location` (default `eastus`).

The Azure identity used for Terraform must be allowed to create role
assignments. The app gets a managed identity with pull-only access to the
registry.

### Google Cloud

Set `GOOGLE_CREDENTIALS` to the service-account JSON credential content,
`TF_VAR_project_id` to the target project ID, and `TF_VAR_image_pusher_email` to
that credential's service-account email. The service account needs
permissions to enable APIs, create Artifact Registry and Cloud Run resources,
and grant repository IAM access. Optionally set `TF_VAR_location` (default
`us-central1`).

The image-push script writes `GOOGLE_CREDENTIALS` to a temporary file only for
the Google Cloud CLI login and removes that file when it exits. Keep the
environment variable in a secure secret store; do not place its value in shell
history or source control.

## State and cleanup

Each directory has a separate local Terraform state, excluded by the root
`.gitignore`. Keep state files private: they can contain provider-generated
values. Back up or move state to an access-controlled remote backend before
using this for shared or production deployments.

To remove a deployment, go to the corresponding provider directory and run:

```powershell
terraform destroy -var="deploy_app=true"
```

Use the same variable values (including Azure registry name and image tag) that
were used when applying.
