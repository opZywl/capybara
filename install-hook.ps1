# install-hook.ps1 - Instala hook SessionEnd no ~/.claude/settings.json
# que roda sync.cmd --background toda vez que voce fecha o Claude Code.
# Resultado: backup de memoria de TODOS seus projetos eh atualizado e
# pushed pro repo capybara-memory automaticamente, sem voce fazer nada.
# Com as memorias desligadas neste PC (memoria.cmd desligar) nao instala nada.
#
# Idempotente. Faz backup do settings.json antes (settings.json.bak-<timestamp>).
# Detecta e remove entradas antigas em qualquer formato (flat ou matcher/hooks)
# que apontem para qualquer caminho *sync.cmd --background* (limpa paths obsoletos
# tipo CLAUDE\sync.cmd quando o repo foi renomeado).
# Usa o formato matcher/hooks que Claude Code valida em SessionEnd.
# Pra remover: uninstall-hook.cmd

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    Write-Host "Hook nao instalado: $bloqueio" -ForegroundColor Yellow
    if (Test-MemoriaDesligada $repoRoot) { exit 0 }
    exit 1
}
$syncCmd = Join-Path $repoRoot "sync.cmd"
if (-not (Test-Path $syncCmd)) {
    Write-Host "ERRO: sync.cmd nao encontrado em $repoRoot" -ForegroundColor Red
    exit 1
}

$settingsPath = Join-Path $env:USERPROFILE ".claude\settings.json"
$settingsDir = Split-Path $settingsPath -Parent
if (-not (Test-Path $settingsDir)) {
    New-Item -ItemType Directory -Force -Path $settingsDir | Out-Null
}

if (Test-Path $settingsPath) {
    $backup = "$settingsPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Copy-Item $settingsPath $backup -Force
    Write-Host "Backup do settings.json em: $backup"
    try {
        $texto = "$(Get-Content $settingsPath -Raw -Encoding UTF8)"
        $settings = if ($texto.Trim()) { $texto | ConvertFrom-Json } else { [PSCustomObject]@{} }
    } catch {
        Write-Host "ERRO: $settingsPath nao eh JSON valido. Conserta antes de rodar." -ForegroundColor Red
        exit 1
    }
} else {
    $settings = [PSCustomObject]@{}
}

$cmdLine = Get-ComandoHook $syncCmd '--background'

if (-not ($settings.PSObject.Properties.Name -contains 'hooks')) {
    $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue ([PSCustomObject]@{}) -Force
}
$hooks = $settings.hooks

$newEntry = [PSCustomObject]@{
    matcher = '.*'
    hooks   = @(
        [PSCustomObject]@{
            type    = 'command'
            command = $cmdLine
            timeout = 15
        }
    )
}

if ($hooks.PSObject.Properties.Name -contains 'SessionEnd') {
    $existing = @($hooks.SessionEnd)
    $filtered = @(Remove-ComandoDoHook $existing 'sync\.(cmd|sh).*--background')
    $hooks.SessionEnd = @($filtered) + @($newEntry)
} else {
    $hooks | Add-Member -NotePropertyName 'SessionEnd' -NotePropertyValue @($newEntry) -Force
}

$json = $settings | ConvertTo-Json -Depth 30
[System.IO.File]::WriteAllText($settingsPath, $json, [System.Text.UTF8Encoding]::new($false))

Write-Host ""
Write-Host "Hook SessionEnd instalado em $settingsPath" -ForegroundColor Green
Write-Host "Comando: $cmdLine"
Write-Host ""
Write-Host "Da proxima vez que voce fechar Claude Code (em qualquer projeto),"
Write-Host "sync.cmd roda em background e da commit + push da memoria nova."
Write-Host ""
Write-Host "Pra remover: rodar uninstall-hook.cmd"
