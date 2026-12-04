# Construit les 6 images Docker, leur donne le nom du registre ACR et les envoie.
# Usage : powershell -ExecutionPolicy Bypass -File .\scripts\push-images.ps1 -Registry <nom-du-registre>
param(
    [Parameter(Mandatory = $true)][string]$Registry,   # nom du registre, SANS .azurecr.io
    [string]$Tag = "0.1.0"                             # version des images (jamais "latest")
)

$services = "api-gateway", "auth-service", "student-service", "course-service", "enrollment-service", "frontend-service"

# Connexion au registre (Docker Desktop doit tourner). Le jeton dure environ 3 heures.
az acr login --name $Registry
if ($LASTEXITCODE -ne 0) { Write-Error "Connexion au registre impossible."; exit 1 }

foreach ($svc in $services) {
    $local  = "student-enrollment/${svc}:$Tag"
    $remote = "$Registry.azurecr.io/student-enrollment/${svc}:$Tag"

    Write-Host "=== $svc ===" -ForegroundColor Cyan
    docker build -t $local "services/$svc"
    if ($LASTEXITCODE -ne 0) { Write-Error "Le build a echoue pour $svc."; exit 1 }

    docker tag $local $remote
    docker push $remote
    if ($LASTEXITCODE -ne 0) { Write-Error "Le push a echoue pour $svc."; exit 1 }
}

Write-Host "Images presentes dans le registre :" -ForegroundColor Green
az acr repository list --name $Registry --output table
