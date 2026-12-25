# test-permissions.ps1 - Valida permissions.ps1 sem aplicar grant-all
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$script = Join-Path $repoRoot 'permissions.ps1'

Write-Host "[test-permissions] parser"
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$tokens, [ref]$errors) | Out-Null
if ($errors) {
    $errors | ForEach-Object { Write-Host "[test-permissions] ERRO: $($_.Extent.StartLineNumber):$($_.Message)" -ForegroundColor Red }
    exit 1
}

Write-Host "[test-permissions] status"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script status | Out-Null
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[test-permissions] OK" -ForegroundColor Green
