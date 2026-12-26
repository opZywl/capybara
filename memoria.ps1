# memoria.ps1 - Liga, desliga e mostra o envio das memorias deste PC pro repo capybara-memory
#
# Uso:
#   memoria.cmd            mostra se este PC envia memorias, e pra onde
#   memoria.cmd ligar      libera o envio, instala o hook e manda na hora o que mudou aqui.
#                          Sem o capybara-memory neste PC, baixa e restaura as memorias antes
#   memoria.cmd ligar https://github.com/SEU-USUARIO/capybara-memory.git
#                          a primeira vez, com o endereco do seu repositorio privado
#   memoria.cmd desligar   tira o hook e trava o envio ate voce ligar de novo

param([string]$acao = 'status', [string]$endereco)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$memRepo = Get-MemoryRepo $repoRoot

function Invoke-Git {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $saida = & git @args 2>&1
    $script:gitEc = $LASTEXITCODE
    $ErrorActionPreference = $prev
    return (@($saida) | ForEach-Object { "$_" }) -join "`n"
}

function Invoke-Capybara([string]$script) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot $script) | Out-Host
    return $LASTEXITCODE
}

function Test-MemoryRepo { return (Test-Path -LiteralPath (Get-MemoryPath $repoRoot '.git')) }

function Test-FaltaRestaurar {
    if ((Read-Enviados $memRepo).Marca.Count -gt 0) { return $false }
    $casa = Join-Path $env:USERPROFILE '.claude'
    $copia = Get-MemoryPath $repoRoot 'backups\global'
    foreach ($item in 'CLAUDE.md', 'skills', 'agents', 'commands') {
        foreach ($f in @(Get-ChildItem -Path (Join-Path $copia $item) -Recurse -File -ErrorAction SilentlyContinue)) {
            if (-not (Test-Path -LiteralPath (Join-Path $casa $f.FullName.Substring($copia.Length + 1)))) { return $true }
        }
    }
    return $false
}

function Set-Sync([bool]$ligado) {
    try { $cfg = Read-SourcesJson $repoRoot } catch {
        Write-Host "Nao gravei: o sources.json esta vazio ou quebrado. Conserte ou apague o arquivo e rode de novo." -ForegroundColor Red
        exit 1
    }
    if (-not $cfg) { $cfg = [PSCustomObject]@{ scan_roots = @((Read-SourcesConfig $repoRoot).scan_roots); extra_projects = [PSCustomObject]@{} } }
    $cfg | Add-Member -NotePropertyName 'sync' -NotePropertyValue $ligado -Force
    Write-SourcesJson $repoRoot $cfg
}

function Show-Status {
    $bloqueio = Get-MemoriaBloqueio $repoRoot
    Write-Host "Memorias: $memRepo$(if (-not (Test-MemoryRepo)) { ' (nao existe neste PC)' })"
    if ($bloqueio) { Write-Host "Envio:    parado - $bloqueio" -ForegroundColor Yellow }
    else { Write-Host 'Envio:    ligado' -ForegroundColor Green }
    Write-Host "Hook:     $(if (Test-HookEnvio) { 'instalado (envia ao fechar cada sessao)' } else { 'nao instalado' })"
}

switch ($acao.ToLower()) {
    'ligar' {
        $falta = Get-MemoryPath $repoRoot '.git\capybara-falta-restaurar'
        if (-not (Test-MemoryRepo)) {
            $url = $endereco
            if (-not $url) {
                $url = (Invoke-Git -C $repoRoot remote get-url origin) -replace '/capybara(\.git)?$', '/capybara-memory.git'
                $env:GIT_TERMINAL_PROMPT = '0'
                $env:GCM_INTERACTIVE = 'never'
            }
            Write-Host "Baixando as memorias de $url ..." -ForegroundColor Cyan
            $saida = Invoke-Git clone -c core.autocrlf=false $url $memRepo
            if ($gitEc -ne 0) {
                Write-Host "Nao deu pra baixar. Nada foi ligado.`n$saida" -ForegroundColor Red
                Write-Host 'Crie no seu GitHub um repositorio privado chamado capybara-memory e rode:' -ForegroundColor Yellow
                Write-Host '  memoria.cmd ligar https://github.com/SEU-USUARIO/capybara-memory.git' -ForegroundColor Yellow
                exit 1
            }
            [System.IO.File]::WriteAllText($falta, '')
        }
        Set-Sync $true
        if ((Invoke-Git -C $memRepo config --get remote.origin.pushurl) -eq $pushTravado) {
            $null = Invoke-Git -C $memRepo config --unset remote.origin.pushurl
        }
        $null = Invoke-Git -C $memRepo config core.hooksPath hooks
        if ((Test-Path -LiteralPath $falta) -or (Test-FaltaRestaurar) -or -not (Invoke-Git -C $memRepo log -1 --format=%h -i --fixed-strings "--grep=[$env:COMPUTERNAME]")) {
            Write-Host 'Primeira vez neste PC: restaurando as memorias antes do primeiro envio...' -ForegroundColor Cyan
            if ((Invoke-Capybara 'setup.ps1') -ne 0) {
                Write-Host 'A restauracao falhou, entao o envio continua desligado. Rode memoria.cmd ligar de novo.' -ForegroundColor Red
                $null = Invoke-Git -C $memRepo config remote.origin.pushurl $pushTravado
                Set-Sync $false
                exit 1
            }
            Remove-Item -LiteralPath $falta -Force -ErrorAction SilentlyContinue
        }
        & "$repoRoot\install-hook.ps1"
        Write-Host ''
        Write-Host 'Mandando o que mudou neste PC...' -ForegroundColor Cyan
        $ec = Invoke-Capybara 'sync.ps1'
        Write-Host ''
        Show-Status
        exit $ec
    }
    'desligar' {
        if (Test-MemoryRepo) { $null = Invoke-Git -C $memRepo config remote.origin.pushurl $pushTravado }
        if (Test-HookEnvio) { & "$repoRoot\uninstall-hook.ps1" }
        Set-Sync $false
        Write-Host ''
        Show-Status
    }
    'status' { Show-Status }
    default {
        Write-Host 'Uso: memoria.cmd [status|ligar [endereco]|desligar]' -ForegroundColor Yellow
        exit 1
    }
}
