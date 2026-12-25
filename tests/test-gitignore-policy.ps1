# test-gitignore-policy.ps1 - Valida memoria/politica de .gitignore do Capybara
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$skillRoot = Join-Path $repoRoot 'skills\capybara-gitignore-hygiene'

Write-Host "[test-gitignore-policy] skill ativa"
foreach ($file in @('SKILL.md', 'templates.md')) {
    $path = Join-Path $skillRoot $file
    if (-not (Test-Path $path)) {
        Write-Host "[test-gitignore-policy] ERRO: ausente $path" -ForegroundColor Red
        exit 1
    }
}

$skill = Get-Content (Join-Path $skillRoot 'SKILL.md') -Raw -Encoding UTF8
$templates = Get-Content (Join-Path $skillRoot 'templates.md') -Raw -Encoding UTF8

foreach ($needle in @(
    'name: capybara-gitignore-hygiene',
    'node_modules/',
    '.env',
    '.next/',
    'coverage/',
    'tmp/',
    'uploads/',
    'git add -A'
)) {
    if (($skill + "`n" + $templates) -notlike "*$needle*") {
        Write-Host "[test-gitignore-policy] ERRO: regra obrigatoria ausente: $needle" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-gitignore-policy] .gitignore do repo"
$gitignore = Get-Content (Join-Path $repoRoot '.gitignore') -Raw -Encoding UTF8
foreach ($needle in @('node_modules/', '.env', '.next/', 'coverage/', 'tmp/', 'uploads/', '/backups/')) {
    if ($gitignore -notlike "*$needle*") {
        Write-Host "[test-gitignore-policy] ERRO: .gitignore nao cobre $needle" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-gitignore-policy] OK" -ForegroundColor Green
