# update.ps1 - Self-update: traz mudancas de outra maquina + reaplica setup + sincroniza.
#
# Cenario: voce trabalhou na PC-A, pushou. Agora na PC-B quer pegar tudo
# e garantir que setup local esta atualizado.
#
# Sequencia:
#   1. git status check (precisa estar limpo)
#   2. git pull --rebase origin main (capybara e, se as memorias estiverem ligadas, capybara-memory)
#   3. setup.ps1 (re-restaura memoria + skills/agents/commands se mudou no backup)
#   4. sync.ps1 (manda pra cima qualquer memoria local nova)
#   5. status.ps1 (confere)
#
# Flags:
#   --force-clean   roda mesmo com dirty working tree (perde mudancas nao commitadas)
#   --no-setup      pula passo 3 (so pull + sync)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$forceClean = $args -contains '--force-clean'
$noSetup = $args -contains '--no-setup'

Push-Location $repoRoot
try {
    Write-Host "=== 1/5 verificando working tree ===" -ForegroundColor Cyan
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $dirty = & git status --porcelain 2>&1
    $ErrorActionPreference = $prev
    if ($dirty -and -not $forceClean) {
        Write-Host "Working tree dirty:" -ForegroundColor Red
        $dirty -split "`n" | Select-Object -First 10 | ForEach-Object { Write-Host "  $_" }
        Write-Host ""
        Write-Host "Commit ou stash antes, ou use --force-clean (perde mudancas)." -ForegroundColor Yellow
        exit 1
    }
    if ($dirty -and $forceClean) {
        Write-Host "AVISO: descartando mudancas nao commitadas (--force-clean)" -ForegroundColor Yellow
        & git reset --hard HEAD 2>&1 | Out-Null
        & git clean -fd 2>&1 | Out-Null
    }
    Write-Host "OK" -ForegroundColor Green
    Write-Host ""

    Write-Host "=== 2/5 git pull --rebase ===" -ForegroundColor Cyan
    $ErrorActionPreference = 'Continue'
    $pullOut = & git pull --rebase origin main 2>&1
    $pullEC = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($pullEC -ne 0) {
        Write-Host "Pull falhou:" -ForegroundColor Red
        $pullOut | ForEach-Object { Write-Host "  $_" }
        Write-Host "Resolva manualmente e re-rode." -ForegroundColor Yellow
        exit 1
    }
    $pullOut | ForEach-Object { Write-Host "  $_" }
    if (-not (Get-MemoriaBloqueio $repoRoot)) {
        $memRepo = Get-MemoryRepo $repoRoot
        $ErrorActionPreference = 'Continue'
        $memOut = & git -C $memRepo pull --rebase --autostash origin main 2>&1
        $memOk = ($LASTEXITCODE -eq 0) -and -not (& git -C $memRepo ls-files --unmerged 2>$null)
        if (-not $memOk) { $null = & git -C $memRepo rebase --abort 2>&1 }
        $ErrorActionPreference = $prev
        $memOut | ForEach-Object { Write-Host "  [memorias] $_" }
        if (-not $memOk) {
            Write-Host "  [memorias] nao deu pra juntar com o GitHub direto. O sync resolve antes do setup:" -ForegroundColor Yellow
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "sync.ps1")
            if ($LASTEXITCODE -ne 0) {
                Write-Host "O sync tambem falhou. Parei antes do setup, pra nao restaurar memoria pela metade." -ForegroundColor Red
                exit 1
            }
        }
    }
    Write-Host ""

    if (-not $noSetup) {
        Write-Host "=== 3/5 setup (restaura memoria local + skills/agents/commands) ===" -ForegroundColor Cyan
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "setup.ps1")
        if ($LASTEXITCODE -ne 0) {
            Write-Host "setup falhou" -ForegroundColor Red
            exit 1
        }
        Write-Host ""
    } else {
        Write-Host "=== 3/5 setup (pulado por --no-setup) ===" -ForegroundColor Yellow
        Write-Host ""
    }

    Write-Host "=== 4/5 sync (manda mudancas locais novas) ===" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "sync.ps1")
    Write-Host ""

    Write-Host "=== 5/5 status ===" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "status.ps1")

    Write-Host ""
    Write-Host "Update completo." -ForegroundColor Green
    exit 0
} finally { Pop-Location }
