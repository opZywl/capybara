# uninstall-hook.ps1 - Remove o hook SessionEnd instalado por install-hook.ps1.
# Detecta entradas em qualquer formato (flat ou matcher/hooks) que apontem
# para *sync.cmd --background* ou *sync.sh --background*, mesmo de paths obsoletos.

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
$settingsPath = Join-Path $env:USERPROFILE ".claude\settings.json"

if (-not (Test-Path $settingsPath)) {
    Write-Host "Nada a remover (settings.json nao existe)."
    exit 0
}

$backup = "$settingsPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Copy-Item $settingsPath $backup -Force
Write-Host "Backup do settings.json em: $backup"

try {
    $settings = Get-Content $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    Write-Host "ERRO: settings.json nao eh JSON valido." -ForegroundColor Red
    exit 1
}

if (-not ($settings.PSObject.Properties.Name -contains 'hooks')) {
    Write-Host "Nada a remover (sem hooks)."
    exit 0
}
if (-not ($settings.hooks.PSObject.Properties.Name -contains 'SessionEnd')) {
    Write-Host "Nada a remover (sem hook SessionEnd)."
    exit 0
}

$existing = @($settings.hooks.SessionEnd)
if (@($existing | Where-Object { Test-IsCapybaraSyncEntry $_ }).Count -eq 0) {
    Write-Host "Nao achei nenhum hook capybara sync."
    exit 0
}

$filtered = @(Remove-ComandoDoHook $existing 'sync\.(cmd|sh).*--background')
if ($filtered.Count -eq 0) {
    $settings.hooks.PSObject.Properties.Remove('SessionEnd')
} else {
    $settings.hooks.SessionEnd = $filtered
}

if (($settings.hooks.PSObject.Properties | Measure-Object).Count -eq 0) {
    $settings.PSObject.Properties.Remove('hooks')
}

$json = $settings | ConvertTo-Json -Depth 30
[System.IO.File]::WriteAllText($settingsPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Host "Hook removido." -ForegroundColor Green
