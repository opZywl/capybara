# test-skills.ps1 - Valida biblioteca de skills Capybara
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot

Write-Host "[test-skills] skills.ps1 verify"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'skills.ps1') verify
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$skillDirs = @(Get-ChildItem (Join-Path $repoRoot 'skills') -Directory -Filter 'capybara-*')
$unexpected = @(Get-ChildItem (Join-Path $repoRoot 'skills') -Directory | Where-Object { $_.Name -notlike 'capybara-*' })
if ($unexpected.Count -gt 0) {
    Write-Host "[test-skills] ERRO: diretorios inesperados em skills/: $($unexpected.Name -join ', ')" -ForegroundColor Red
    exit 1
}
if ($skillDirs.Count -lt 10) {
    Write-Host "[test-skills] ERRO: poucas skills: $($skillDirs.Count)" -ForegroundColor Red
    exit 1
}

foreach ($skill in $skillDirs) {
    $skillFile = Join-Path $skill.FullName 'SKILL.md'
    if (-not (Test-Path $skillFile)) {
        Write-Host "[test-skills] ERRO: SKILL.md ausente em $($skill.Name)" -ForegroundColor Red
        exit 1
    }
    $raw = Get-Content $skillFile -Raw -Encoding UTF8
    if ($raw -notmatch "(?m)^name:\s*$($skill.Name)\s*$") {
        Write-Host "[test-skills] ERRO: name nao bate em $($skill.Name)" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-skills] OK" -ForegroundColor Green
