# test-doctor.ps1 - Valida o diagnostico ponta a ponta do Capybara
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot

Write-Host "[test-doctor] doctor.ps1 --ci --skip-git-clean"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'doctor.ps1') --ci --skip-git-clean
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[test-doctor] OK" -ForegroundColor Green
