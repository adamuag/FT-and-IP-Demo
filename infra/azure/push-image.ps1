param(
    [Parameter()]
    [ValidatePattern('^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$')]
    [string]$Tag = "latest"
)

$ErrorActionPreference = "Stop"

foreach ($name in @("ARM_CLIENT_ID", "ARM_CLIENT_SECRET", "ARM_TENANT_ID", "ARM_SUBSCRIPTION_ID")) {
    if (-not [Environment]::GetEnvironmentVariable($name)) {
        throw "Set $name before pushing the image."
    }
}

$registryName = (& terraform "-chdir=$PSScriptRoot" output -raw registry_name).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the Azure Container Registry name. Apply Terraform with deploy_app=false first."
}
$registryHost = (& terraform "-chdir=$PSScriptRoot" output -raw registry_login_server).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the Azure Container Registry login server."
}
$imageRepository = (& terraform "-chdir=$PSScriptRoot" output -raw image_repository).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the image repository from Terraform."
}

$configDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ("azure-cli-" + [guid]::NewGuid().ToString("N"))
$previousConfigDirectory = $env:AZURE_CONFIG_DIR
$env:AZURE_CONFIG_DIR = $configDirectory
$loggedIn = $false
try {
    az login --service-principal --username $env:ARM_CLIENT_ID --password $env:ARM_CLIENT_SECRET --tenant $env:ARM_TENANT_ID --output none
    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI login failed."
    }
    az account set --subscription $env:ARM_SUBSCRIPTION_ID
    if ($LASTEXITCODE -ne 0) {
        throw "Could not select the Azure subscription."
    }
    az acr login --name $registryName
    if ($LASTEXITCODE -ne 0) {
        throw "Docker could not authenticate to Azure Container Registry."
    }
    $loggedIn = $true

    $repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $image = "${imageRepository}:${Tag}"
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
        docker logout $registryHost | Out-Null
    }
    if ($previousConfigDirectory) {
        $env:AZURE_CONFIG_DIR = $previousConfigDirectory
    }
    else {
        Remove-Item Env:AZURE_CONFIG_DIR -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $configDirectory -Recurse -Force -ErrorAction SilentlyContinue
}
