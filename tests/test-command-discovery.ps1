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

Write-Host "[test-command-discovery] pasta que o cmd nao le dentro do atalho"
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ('capybara-atalhos-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pathAntes = $env:Path
function Add-CapybaraPathToUser($PathToAdd, [switch]$DryRun) { return [PSCustomObject]@{ Added = $false; Reason = 'teste' } }
try {
    $atalhos = Join-Path $temp 'atalhos'
    New-Item -ItemType Directory -Force -Path $atalhos | Out-Null
    foreach ($caso in @(@{ Nome = 'Tom & Jerry'; Grava = $true }, @{ Nome = "Jo$([char]0xE3)o"; Grava = $false }, @{ Nome = '100% meu'; Grava = $false }, @{ Nome = 'a^b'; Grava = $false })) {
        $pasta = Join-Path $temp $caso.Nome
        New-Item -ItemType Directory -Force -Path $pasta | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $pasta 'capy-teste.cmd'), "@echo off`r`necho rodou`r`n")
        $atalho = Join-Path $atalhos 'capy-teste.cmd'
        [System.IO.File]::WriteAllText($atalho, (New-CapybaraCommandShimContent 'C:\velho\capy-teste.cmd'))
        $env:Path = "$atalhos;$env:SystemRoot\System32;$pasta"
        $null = Install-CapybaraCommandDiscovery -RepoRoot $pasta -ShimDir $atalhos
        if ((Test-Path -LiteralPath $atalho) -ne $caso.Grava) {
            Write-Host "[test-command-discovery] ERRO: atalho com o repo em '$($caso.Nome)' deveria $(if ($caso.Grava) { 'existir' } else { 'sair' })" -ForegroundColor Red
            exit 1
        }
        $saida = "$(& cmd.exe /d /c capy-teste.cmd 2>&1)"
        if ($saida -notmatch 'rodou') {
            Write-Host "[test-command-discovery] ERRO: comando nao roda com o repo em '$($caso.Nome)': $saida" -ForegroundColor Red
            exit 1
        }
    }
} finally {
    $env:Path = $pathAntes
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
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
