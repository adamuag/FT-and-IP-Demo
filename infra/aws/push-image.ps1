param(
    [Parameter()]
    [ValidatePattern('^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$')]
    [string]$Tag = "latest"
)

$ErrorActionPreference = "Stop"

if (-not $env:AWS_ACCESS_KEY_ID -or -not $env:AWS_SECRET_ACCESS_KEY) {
    throw "Set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY before pushing."
}

$registry = (& terraform "-chdir=$PSScriptRoot" output -raw registry_url).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the ECR repository URL. Apply Terraform with deploy_app=false first."
}
$region = (& terraform "-chdir=$PSScriptRoot" output -raw aws_region).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the AWS region from Terraform."
}

$repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$image = "${registry}:${Tag}"

$loggedIn = $false
try {
    aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry
    if ($LASTEXITCODE -ne 0) {
        throw "Docker could not authenticate to ECR."
    }
    $loggedIn = $true
    docker build --tag $image $repositoryRoot
    if ($LASTEXITCODE -ne 0) {
        throw "Docker image build failed."
    }
    docker push $image
    if ($LASTEXITCODE -ne 0) {
        throw "Docker image push failed."
    }
}
finally {
    if ($loggedIn) {
        docker logout $registry | Out-Null
    }
}
