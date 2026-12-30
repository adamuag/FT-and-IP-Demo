param(
    [Parameter()]
    [ValidatePattern('^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$')]
    [string]$Tag = "latest"
)

$ErrorActionPreference = "Stop"

if (-not $env:GOOGLE_CREDENTIALS) {
    throw "Set GOOGLE_CREDENTIALS to the service-account JSON content before pushing."
}

$registryHost = (& terraform "-chdir=$PSScriptRoot" output -raw registry_host).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the Artifact Registry host. Apply Terraform with deploy_app=false first."
}
$imageRepository = (& terraform "-chdir=$PSScriptRoot" output -raw image_repository).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the image repository from Terraform."
}
$projectId = (& terraform "-chdir=$PSScriptRoot" output -raw project_id).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the Google Cloud project ID from Terraform."
}

$credentialsPath = Join-Path ([System.IO.Path]::GetTempPath()) ("gcp-credentials-" + [guid]::NewGuid().ToString("N") + ".json")
$configDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ("gcloud-" + [guid]::NewGuid().ToString("N"))
$previousConfigDirectory = $env:CLOUDSDK_CONFIG
$env:CLOUDSDK_CONFIG = $configDirectory
$loggedIn = $false
try {
    [System.IO.File]::WriteAllText($credentialsPath, $env:GOOGLE_CREDENTIALS)
    gcloud auth activate-service-account --key-file=$credentialsPath --project=$projectId --quiet
    if ($LASTEXITCODE -ne 0) {
        throw "Google Cloud CLI authentication failed."
    }

    $repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $image = "${imageRepository}:${Tag}"

    gcloud auth print-access-token | docker login --username oauth2accesstoken --password-stdin "https://${registryHost}"
    if ($LASTEXITCODE -ne 0) {
        throw "Docker could not authenticate to Artifact Registry."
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
        docker logout $registryHost | Out-Null
    }
    if ($previousConfigDirectory) {
        $env:CLOUDSDK_CONFIG = $previousConfigDirectory
    }
    else {
        Remove-Item Env:CLOUDSDK_CONFIG -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $credentialsPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $configDirectory -Recurse -Force -ErrorAction SilentlyContinue
}
