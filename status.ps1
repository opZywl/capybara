# status.ps1 - Dashboard do estado do backup
#
# Mostra:
#   - O que falta enviar e o que chegou de outro PC (sync.ps1 --check-only)
#   - Ultimo sync commit
#   - Estado git (ahead/behind, dirty)
#   - Hook SessionEnd instalado?
#   - Skills Capybara instaladas?
#   - sources.json scan_roots
#   - Ultimas 5 entradas de logs/sync.log

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$claudeHome = Join-Path $env:USERPROFILE ".claude"
$claudeSettings = Join-Path $claudeHome "settings.json"

Write-Host "==== capybara backup status ====" -ForegroundColor Cyan
Write-Host "Repo: $repoRoot"
$memRepo = Get-MemoryRepo $repoRoot
$bloqueio = Get-MemoriaBloqueio $repoRoot
Write-Host "Memorias: $memRepo"
if ($bloqueio) { Write-Host "Envio: parado - $bloqueio" -ForegroundColor Yellow } else { Write-Host "Envio: ligado" -ForegroundColor Green }
$cfg = Read-SourcesConfig $repoRoot
Write-Host "Scan roots: $($cfg.scan_roots -join '; ')"
if ($cfg.extra_projects -and (($cfg.extra_projects.Keys | Measure-Object).Count -gt 0)) {
    Write-Host "Extra projects: $((@($cfg.extra_projects.Keys)) -join ', ')"
}
Write-Host ""

if (-not $bloqueio) {
    Write-Host "--- O que falta enviar ---" -ForegroundColor Yellow
    & (Join-Path $repoRoot 'sync.ps1') --check-only --no-chats
    Write-Host ""
}

Write-Host "--- Git ---" -ForegroundColor Yellow
Push-Location $repoRoot
$ErrorActionPreference = 'Continue'
try {
    $branch = git rev-parse --abbrev-ref HEAD 2>$null
    $statusOut = git status -sb 2>$null
    $lastSync = if (Test-Path -LiteralPath (Get-MemoryPath $repoRoot ".git")) { git -C $memRepo log --pretty=format:'%h %ar  %s' --grep='^sync:' -1 2>$null }
    Write-Host "  Branch: $branch"
    Write-Host "  Status: $($statusOut -split "`n" | Select-Object -First 1)"
    Write-Host "  Ultimo sync: $(if ($lastSync) { $lastSync } else { '(nenhum ainda)' })"
    $dirty = git status --porcelain 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  Esta pasta nao veio do git clone, entao nao recebe versao nova." -ForegroundColor Yellow
    } elseif ($dirty) {
        Write-Host "  Dirty files:" -ForegroundColor Red
        $dirty -split "`n" | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
    } else {
        Write-Host "  Working tree limpo." -ForegroundColor Green
    }
} finally { $ErrorActionPreference = 'Stop'; Pop-Location }

Write-Host ""
Write-Host "--- Hook SessionEnd ---" -ForegroundColor Yellow
if (Test-HookEnvio) {
    Write-Host "  Instalado." -ForegroundColor Green
} else {
    Write-Host "  Nao instalado. Para ativar: memoria.cmd ligar" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "--- Skills Capybara ---" -ForegroundColor Yellow
$activeSkills = @(Get-ChildItem (Join-Path $repoRoot "skills") -Directory -Filter "capybara-*" -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName "SKILL.md") })
$installedSkills = @(Get-ChildItem (Join-Path $claudeHome "skills") -Directory -Filter "capybara-*" -ErrorAction SilentlyContinue)
Write-Host "  Ativas no repo: $($activeSkills.Count)"
Write-Host "  Instaladas em ~/.claude/skills: $($installedSkills.Count)"
$sessionStartFound = $false
if (Test-Path $claudeSettings) {
    try {
        $settings = Get-Content $claudeSettings -Raw | ConvertFrom-Json
        $sessionStart = @($settings.hooks.SessionStart)
        foreach ($entry in $sessionStart) {
            if ($entry.command -and $entry.command -like "*agent-hooks*run-hook.cmd*") { $sessionStartFound = $true }
            if ($entry.hooks) {
                foreach ($h in @($entry.hooks)) {
                    if ($h.command -and $h.command -like "*agent-hooks*run-hook.cmd*") { $sessionStartFound = $true }
                }
            }
        }
    } catch {}
}
if ($sessionStartFound) {
    Write-Host "  Hook SessionStart: instalado" -ForegroundColor Green
} else {
    Write-Host "  Hook SessionStart: nao instalado. Para ativar: skills.cmd install" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "--- Ultimas 5 entradas do logs/sync.log ---" -ForegroundColor Yellow
$logFile = Join-Path $repoRoot "logs\sync.log"
if (Test-Path $logFile) {
    Get-Content $logFile -Tail 5 | ForEach-Object { Write-Host "  $_" }
} else {
    Write-Host "  (nenhum log ainda)" -ForegroundColor Yellow
}
Write-Host ""
