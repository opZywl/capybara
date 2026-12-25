# test-command-discovery.ps1 - Valida descoberta global segura dos comandos Capybara no PowerShell
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'lib-command-discovery.ps1')

Write-Host "[test-command-discovery] funcoes basicas"
if (Test-CapybaraSafePathEntry '.') {
    Write-Host "[test-command-discovery] ERRO: '.' nunca pode ser PATH seguro" -ForegroundColor Red
    exit 1
}
if (-not (Test-CapybaraSafePathEntry $repoRoot)) {
    Write-Host "[test-command-discovery] ERRO: repoRoot deveria ser PATH seguro" -ForegroundColor Red
    exit 1
}

$commands = @(Get-CapybaraCommandNames $repoRoot)
foreach ($expected in @('bootstrap.cmd', 'skills.cmd', 'doctor.cmd', 'sync.cmd')) {
    if ($commands -notcontains $expected) {
        Write-Host "[test-command-discovery] ERRO: comando esperado ausente: $expected" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-command-discovery] dry-run"
$dry = Install-CapybaraCommandDiscovery -RepoRoot $repoRoot -ShimDir (Join-Path ([System.IO.Path]::GetTempPath()) 'capybara-command-discovery-dry-run') -DryRun
if ($dry.CommandCount -lt 10) {
    Write-Host "[test-command-discovery] ERRO: poucos comandos detectados no dry-run: $($dry.CommandCount)" -ForegroundColor Red
    exit 1
}

Write-Host "[test-command-discovery] conteudo de shim"
$content = New-CapybaraCommandShimContent (Join-Path $repoRoot 'skills.cmd')
foreach ($needle in @('capybara-command-shim', 'call "', 'skills.cmd" %*')) {
    if ($content -notlike "*$needle*") {
        Write-Host "[test-command-discovery] ERRO: shim sem marcador/conteudo: $needle" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-command-discovery] docs PowerShell"
foreach ($doc in @('README.md', 'README.pt-BR.md', 'SETUP.md', 'CLAUDE.md')) {
    $raw = Get-Content (Join-Path $repoRoot $doc) -Raw -Encoding UTF8
    if ($raw -notlike '*.\bootstrap.cmd*') {
        Write-Host "[test-command-discovery] ERRO: $doc nao mostra .\bootstrap.cmd para primeiro boot PowerShell" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[test-command-discovery] OK" -ForegroundColor Green
