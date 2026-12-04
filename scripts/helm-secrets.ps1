# Cree un fichier de valeurs avec des mots de passe aleatoires, HORS du depot.
# Usage : powershell -ExecutionPolicy Bypass -File .\scripts\helm-secrets.ps1
$fichier = Join-Path $HOME "helm-secrets.yaml"
if (Test-Path $fichier) {
    Write-Host "Le fichier existe deja, il n'est pas recree : $fichier"
    exit 0
}

function New-RandomString($nbBytes) {
    $b = New-Object byte[] $nbBytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($b)
    return [Convert]::ToBase64String($b)
}

$db  = (New-RandomString 18) -replace '[^A-Za-z0-9]', 'x'
$jwt = (New-RandomString 48) -replace '[^A-Za-z0-9]', 'x'

$lignes = @("secrets:", "  dbPassword: `"$db`"", "  jwtSecret: `"$jwt`"")
Set-Content -Path $fichier -Value $lignes -Encoding ascii
Write-Host "Fichier cree : $fichier (ne jamais le mettre dans Git)"
