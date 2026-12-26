# update.ps1 - Baixa a versao nova do capybara, envia o que voce mudou neste PC, traz o que veio do outro e reinstala as skills
#
# Flags:
#   --so-baixar     so baixa a versao nova (e o que o capybara.cmd usa)
#   --no-setup      baixa e envia, sem trazer nem reinstalar
#   --force-clean   joga fora o que voce mudou nesta pasta antes de baixar

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$soBaixar = $args -contains '--so-baixar'
$semSetup = $args -contains '--no-setup'
$limpa = $args -contains '--force-clean'

function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    $saida = & git -C $repoRoot @args 2>&1
    $script:gitEc = $LASTEXITCODE
    return @($saida | ForEach-Object { "$_" })
}

function Invoke-Capybara([string]$script) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot $script) | Out-Host
    return $LASTEXITCODE
}

function Test-RebaseParado {
    return @('rebase-merge', 'rebase-apply' | Where-Object { Test-Path -LiteralPath (Join-Path $repoRoot ".git\$_") }).Count -gt 0
}

function Update-Pasta {
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
        Write-Host 'Esta pasta nao veio de um git clone, entao nao da para baixar a versao nova por aqui.' -ForegroundColor Yellow
        return $false
    }
    if (Test-RebaseParado) {
        Write-Host 'Ha um git rebase parado nesta pasta. Termine com git rebase --continue ou desfaca com git rebase --abort, e rode de novo.' -ForegroundColor Yellow
        return $false
    }
    if ($limpa -and (Invoke-Git status --porcelain)) {
        Write-Host 'Jogando fora o que voce mudou nesta pasta (--force-clean).' -ForegroundColor Yellow
        $null = Invoke-Git reset --hard HEAD
        $null = Invoke-Git clean -fd
    }
    $antes = "$(Invoke-Git rev-parse HEAD)"
    $saida = Invoke-Git pull --rebase --autostash origin main
    if ($gitEc -ne 0) {
        if (Test-RebaseParado) {
            $null = Invoke-Git rebase --abort
            Write-Host 'A versao nova mexe nas mesmas linhas que os commits que voce fez nesta pasta. Deixei tudo como estava.' -ForegroundColor Yellow
            Write-Host 'Para juntar os dois na mao: git pull --rebase origin main' -ForegroundColor Yellow
        } else {
            Write-Host 'Nao deu para baixar a versao nova:' -ForegroundColor Yellow
            $saida | Select-Object -Last 5 | ForEach-Object { Write-Host "  $_" }
        }
        return $false
    }
    if (Invoke-Git ls-files --unmerged) {
        if (-not (Invoke-Git stash list)) {
            Write-Host 'A versao nova brigou com o que voce mudou nesta pasta. Resolva os arquivos marcados no git status e rode de novo.' -ForegroundColor Yellow
            return $false
        }
        $null = Invoke-Git reset --hard HEAD
        Write-Host 'A versao nova mexe nas mesmas linhas que voce mudou nesta pasta. Fiquei com a nova e guardei a sua.' -ForegroundColor Yellow
        Write-Host 'Para ver a sua: git stash show -p' -ForegroundColor Yellow
    }
    $novidades = @(Invoke-Git log --format=%s --no-merges "$antes..FETCH_HEAD")
    if ($novidades.Count -eq 0) {
        Write-Host 'Voce ja esta na versao mais nova.' -ForegroundColor Green
    } else {
        Write-Host 'Versao nova baixada. O que mudou:' -ForegroundColor Green
        $novidades | Select-Object -First 8 | ForEach-Object { Write-Host "  - $_" }
        if ($novidades.Count -gt 8) { Write-Host '  - e mais. Para ver tudo: git log' }
    }
    return $true
}

if ($soBaixar) { exit [int](-not (Update-Pasta)) }

Write-Host '=== 1/4 Baixando a versao nova ===' -ForegroundColor Cyan
if (-not (Update-Pasta)) { exit 1 }

Write-Host ''
Write-Host '=== 2/4 Enviando o que mudou neste PC ===' -ForegroundColor Cyan
$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    Write-Host "Nada enviado: $bloqueio" -ForegroundColor Yellow
} elseif ((Invoke-Capybara 'sync.ps1') -ne 0) {
    Write-Host 'O envio falhou. Parei antes do setup, pra nao restaurar memoria pela metade.' -ForegroundColor Red
    exit 1
}

Write-Host ''
if ($semSetup) {
    Write-Host '=== 3/4 Trazer e reinstalar: pulado por --no-setup ===' -ForegroundColor Yellow
} else {
    Write-Host '=== 3/4 Trazendo o que veio de outro PC e reinstalando as skills ===' -ForegroundColor Cyan
    if ((Invoke-Capybara 'setup.ps1') -ne 0) {
        Write-Host 'O setup falhou.' -ForegroundColor Red
        exit 1
    }
}

Write-Host ''
Write-Host '=== 4/4 Como ficou ===' -ForegroundColor Cyan
$null = Invoke-Capybara 'status.ps1'
Write-Host ''
Write-Host 'Pronto.' -ForegroundColor Green
exit 0
