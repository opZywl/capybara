# bootstrap.ps1 - All-in-one para maquina nova:
#   1. setup.ps1 (restore + sources.json default + pre-commit hook + skills/agents/commands global)
#   2. install-hook.ps1 (envia as memorias ao fechar a sessao; so com o capybara-memory ligado)
#   3. permissions.ps1 grant-all (OPT-IN via --grant-all, libera bypassPermissions no Claude + Cursor/Codex/Gemini/Copilot)
#   4. sync.ps1 (primeiro sync agora; so com o capybara-memory ligado)
#   5. status.ps1 (confere estado)
#
# Flags:
#   --no-hook      pula o install-hook (auto-sync nao sera ativado)
#   --grant-all    ativa bypassPermissions + allowlist ampla em Claude/Cursor/Codex/Gemini/Copilot. CUIDADO: desativa prompts de aprovacao.

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$skipHook  = $args -contains '--no-hook'
$grantAll  = $args -contains '--grant-all'

Write-Host "=== 1/5 setup ===" -ForegroundColor Cyan
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "setup.ps1")
if ($LASTEXITCODE -ne 0) { Write-Host "setup falhou" -ForegroundColor Red; exit 1 }

$semMemoria = Get-MemoriaBloqueio $repoRoot
if ($semMemoria) {
    Write-Host ""
    Write-Host "=== 2/5 install-hook (pulado: $semMemoria) ===" -ForegroundColor DarkGray
} elseif (-not $skipHook) {
    Write-Host ""
    Write-Host "=== 2/5 install-hook ===" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "install-hook.ps1")
    if ($LASTEXITCODE -ne 0) { Write-Host "install-hook falhou (continuando)" -ForegroundColor Yellow }
} else {
    Write-Host ""
    Write-Host "=== 2/5 install-hook (pulado por --no-hook) ===" -ForegroundColor Yellow
}

if ($grantAll) {
    Write-Host ""
    Write-Host "=== 3/5 permissions grant-all ===" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "permissions.ps1") grant-all
    if ($LASTEXITCODE -ne 0) { Write-Host "permissions grant-all falhou (continuando)" -ForegroundColor Yellow }
} else {
    Write-Host ""
    Write-Host "=== 3/5 permissions (pulado: passe --grant-all pra ativar bypassPermissions) ===" -ForegroundColor DarkGray
}

Write-Host ""
if ($semMemoria) {
    Write-Host "=== 4/5 sync (pulado: $semMemoria) ===" -ForegroundColor DarkGray
} else {
    Write-Host "=== 4/5 sync ===" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "sync.ps1")
}

Write-Host ""
Write-Host "=== 5/5 status ===" -ForegroundColor Cyan
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "status.ps1")

Write-Host ""
Write-Host "Bootstrap completo." -ForegroundColor Green
if (-not $grantAll) {
    Write-Host "Pra liberar todas permissoes do Claude/Cursor/Codex/Gemini/Copilot (sem prompts), rode: permissions.cmd grant-all" -ForegroundColor DarkGray
}
