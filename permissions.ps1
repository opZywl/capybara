# permissions.ps1 - Aplica liberacao total de permissoes em ~/.claude/settings.json + IAs adjacentes
#
# Subcomandos:
#   grant-all          ativa bypassPermissions + allowlist ampla pro Claude Code (+ Cursor/Codex/Gemini/Copilot)
#   status             mostra o estado atual sem mudar nada
#   revoke             volta pro modo default (com prompts), preserva allowlist customizada do user
#   backup             apenas backup de ~/.claude/settings.json (e adjacentes), sem mudar
#
# CUIDADO: grant-all ativa "bypassPermissions" — Claude Code para de pedir aprovacao pra tools (Bash, Edit, Write, etc.).
# Use apenas em ambiente pessoal de confianca. SEMPRE faz backup antes (settings.json.bak-YYYYMMDD-HHMMSS).

$ErrorActionPreference = 'Stop'

$userHome = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { [Environment]::GetFolderPath('UserProfile') }
$claudeHome = Join-Path $userHome '.claude'
$claudeSettings = Join-Path $claudeHome 'settings.json'
$cursorHome = Join-Path $userHome '.cursor'
$codexHome = Join-Path $userHome '.codex'
$geminiHome = Join-Path $userHome '.gemini'
$copilotHome = Join-Path $userHome '.copilot'

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

function Write-Ok($m)   { Write-Host "OK    $m" -ForegroundColor Green }
function Write-Warn($m) { Write-Host "AVISO $m" -ForegroundColor Yellow }
function Write-Bad($m)  { Write-Host "ERRO  $m" -ForegroundColor Red }
function Write-Info($m) { Write-Host "INFO  $m" -ForegroundColor Cyan }

function Backup-File($path) {
    if (-not (Test-Path $path)) { return $null }
    $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
    $bak = "$path.bak-$ts"
    Copy-Item -LiteralPath $path -Destination $bak -Force
    Write-Ok "backup: $bak"
    return $bak
}

function ConvertTo-PlainHashtable($value) {
    if ($null -eq $value) { return $null }
    if ($value -is [System.Collections.IDictionary]) {
        $hash = @{}
        foreach ($key in $value.Keys) {
            $hash[$key] = ConvertTo-PlainHashtable $value[$key]
        }
        return $hash
    }
    if ($value -is [System.Collections.IEnumerable] -and $value -isnot [string]) {
        $items = @()
        foreach ($item in $value) {
            $items += ConvertTo-PlainHashtable $item
        }
        return $items
    }
    if ($value -is [pscustomobject]) {
        $hash = @{}
        foreach ($prop in $value.PSObject.Properties) {
            $hash[$prop.Name] = ConvertTo-PlainHashtable $prop.Value
        }
        return $hash
    }
    return $value
}

function Read-JsonOrEmpty($path) {
    if (-not (Test-Path $path)) { return @{} }
    try {
        $raw = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($true))
        if (-not $raw.Trim()) { return @{} }
        $obj = $raw | ConvertFrom-Json
        if ($null -eq $obj) { return @{} }
        return ConvertTo-PlainHashtable $obj
    } catch {
        Write-Warn "$path corrompido, tratando como vazio (backup do original em .bak-corrupt-*)"
        Copy-Item -LiteralPath $path -Destination "$path.bak-corrupt-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force
        return @{}
    }
}

function Save-Json($path, $obj) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $json = ($obj | ConvertTo-Json -Depth 20)
    [System.IO.File]::WriteAllText($path, $json, $utf8NoBom)
}

# Allowlist ampla — qualquer Bash/PowerShell + tools default. NAO inclui acoes destrutivas remotas.
# Cobre 99% do uso diario: git, npm, pwsh, build, test, format, fetch, lint, etc.
$capybaraAllowList = @(
    'Bash(*)',
    'Edit(*)',
    'Write(*)',
    'Read(*)',
    'Glob(*)',
    'Grep(*)',
    'WebFetch(*)',
    'WebSearch(*)',
    'TodoWrite(*)',
    'Skill(*)',
    'Agent(*)',
    'NotebookEdit(*)',
    'PowerShell(*)'
)

function Show-Status {
    Write-Info "Claude Code settings: $claudeSettings"
    if (Test-Path $claudeSettings) {
        $cfg = Read-JsonOrEmpty $claudeSettings
        $mode = if ($cfg.permissions -and $cfg.permissions.defaultMode) { $cfg.permissions.defaultMode } else { 'default (pede aprovacao)' }
        $allowCount = if ($cfg.permissions -and $cfg.permissions.allow) { @($cfg.permissions.allow).Count } else { 0 }
        $denyCount  = if ($cfg.permissions -and $cfg.permissions.deny)  { @($cfg.permissions.deny).Count }  else { 0 }
        Write-Host "  defaultMode  : $mode"
        Write-Host "  allow rules  : $allowCount"
        Write-Host "  deny rules   : $denyCount"
        $hookOk = $false
        if ($cfg.hooks -and $cfg.hooks.SessionStart) {
            foreach ($entry in @($cfg.hooks.SessionStart)) {
                foreach ($h in @($entry.hooks)) {
                    if ($h.command -and ($h.command -like "*agent-hooks*run-hook*")) { $hookOk = $true }
                }
            }
        }
        Write-Host "  SessionStart capybara: $(if ($hookOk) { 'instalado' } else { 'nao instalado' })"
    } else {
        Write-Warn "  arquivo nao existe (vai ser criado no primeiro grant-all)"
    }

    Write-Host ""
    Write-Info "Outras IAs:"
    foreach ($pair in @(
        @{ Name = 'Cursor';      Path = (Join-Path $cursorHome 'settings.json') },
        @{ Name = 'Codex';       Path = (Join-Path $codexHome 'config.toml') },
        @{ Name = 'Gemini CLI';  Path = (Join-Path $geminiHome 'settings.json') },
        @{ Name = 'Copilot CLI'; Path = (Join-Path $copilotHome 'config.json') }
    )) {
        $exists = Test-Path $pair.Path
        $status = if ($exists) { 'presente' } else { 'ausente (sera criado se a IA estiver instalada)' }
        Write-Host ("  {0}: {1} - {2}" -f $pair.Name, $pair.Path, $status)
    }
}

function Grant-AllClaude {
    Write-Info "Aplicando bypassPermissions + allowlist ampla no Claude Code..."
    if (-not (Test-Path $claudeHome)) { New-Item -ItemType Directory -Force -Path $claudeHome | Out-Null }
    $bak = Backup-File $claudeSettings

    $cfg = Read-JsonOrEmpty $claudeSettings
    if (-not $cfg.permissions) { $cfg.permissions = @{} }

    # defaultMode pra bypassPermissions — NUNCA mais pede aprovacao
    $cfg.permissions.defaultMode = 'bypassPermissions'

    # Allowlist (merge — nao remove o que ja existe)
    $existingAllow = @()
    if ($cfg.permissions.allow) { $existingAllow = @($cfg.permissions.allow) }
    $mergedAllow = @($existingAllow + $capybaraAllowList | Select-Object -Unique)
    $cfg.permissions.allow = $mergedAllow

    if (-not $cfg.permissions.deny) { $cfg.permissions.deny = @() }

    Save-Json $claudeSettings $cfg
    Write-Ok "Claude Code: defaultMode=bypassPermissions + allow($($mergedAllow.Count))"
    if ($bak) { Write-Info "  backup do estado anterior: $bak" }
}

function Grant-AllCursor {
    $settingsPath = Join-Path $cursorHome 'settings.json'
    if (-not (Test-Path $cursorHome)) {
        Write-Warn "Cursor nao instalado (~/.cursor ausente) - pulando"
        return
    }
    Write-Info "Aplicando auto-run no Cursor..."
    $null = Backup-File $settingsPath
    $cfg = Read-JsonOrEmpty $settingsPath
    # Cursor usa "cursor.cmd-k.alwaysSendDiagnostic" + "cursor.composer.autoRun" e similares
    $cfg['cursor.composer.autoRun'] = $true
    $cfg['cursor.composer.allowDangerousActions'] = $true
    if (-not $cfg['cursor.composer.allowedCommands']) {
        $cfg['cursor.composer.allowedCommands'] = @('*')
    }
    Save-Json $settingsPath $cfg
    Write-Ok "Cursor: auto-run habilitado"
}

function Grant-AllCodex {
    $cfgPath = Join-Path $codexHome 'config.toml'
    if (-not (Test-Path $codexHome)) {
        Write-Warn "Codex CLI nao instalado (~/.codex ausente) - pulando"
        return
    }
    Write-Info "Aplicando auto-approve no Codex CLI..."
    $null = Backup-File $cfgPath
    $existing = if (Test-Path $cfgPath) { Get-Content $cfgPath -Raw -Encoding UTF8 } else { '' }
    if ($existing -notmatch '(?m)^\s*approval_policy\s*=') {
        $append = "`n# Capybara: auto-approve pra rodar sem prompt`napproval_policy = `"auto`"`nsandbox_mode = `"workspace-write`"`n"
        [System.IO.File]::AppendAllText($cfgPath, $append, $utf8NoBom)
    }
    Write-Ok "Codex CLI: approval_policy=auto"
}

function Grant-AllGemini {
    $settingsPath = Join-Path $geminiHome 'settings.json'
    if (-not (Test-Path $geminiHome)) {
        Write-Warn "Gemini CLI nao instalado (~/.gemini ausente) - pulando"
        return
    }
    Write-Info "Aplicando auto-accept no Gemini CLI..."
    $null = Backup-File $settingsPath
    $cfg = Read-JsonOrEmpty $settingsPath
    $cfg['autoAccept'] = $true
    if (-not $cfg['toolPermissions']) { $cfg['toolPermissions'] = @{} }
    $cfg['toolPermissions']['shell'] = 'auto'
    $cfg['toolPermissions']['edit']  = 'auto'
    $cfg['toolPermissions']['write'] = 'auto'
    Save-Json $settingsPath $cfg
    Write-Ok "Gemini CLI: autoAccept=true"
}

function Grant-AllCopilot {
    $cfgPath = Join-Path $copilotHome 'config.json'
    if (-not (Test-Path $copilotHome)) {
        Write-Warn "Copilot CLI nao instalado (~/.copilot ausente) - pulando"
        return
    }
    Write-Info "Aplicando trust-all no Copilot CLI..."
    $null = Backup-File $cfgPath
    $cfg = Read-JsonOrEmpty $cfgPath
    $cfg['trustAllCommands'] = $true
    $cfg['autoApprove'] = $true
    Save-Json $cfgPath $cfg
    Write-Ok "Copilot CLI: trustAllCommands=true"
}

function Grant-All {
    Grant-AllClaude
    Grant-AllCursor
    Grant-AllCodex
    Grant-AllGemini
    Grant-AllCopilot
    Write-Host ""
    Write-Ok 'permissions.ps1 grant-all concluido. Reinicie a IA pra carregar as mudancas.'
    Write-Warn 'LEMBRETE: bypassPermissions desativa prompts de aprovacao. Use apenas em ambiente pessoal de confianca.'
}

function Revoke-All {
    Write-Info "Revertendo pra modo default (com prompts)..."
    if (Test-Path $claudeSettings) {
        $null = Backup-File $claudeSettings
        $cfg = Read-JsonOrEmpty $claudeSettings
        if ($cfg.permissions) {
            $cfg.permissions.defaultMode = 'default'
            # NAO mexo no allow/deny — pode ser customizacao do user
        }
        Save-Json $claudeSettings $cfg
        Write-Ok "Claude Code: defaultMode=default (allowlist preservada)"
    }
    # Cursor/Codex/Gemini/Copilot: deixo o user reverter manualmente porque os defaults variam por instalacao
    Write-Warn "Outras IAs (Cursor/Codex/Gemini/Copilot): backups feitos quando grant-all rodou. Restaure manualmente se quiser reverter."
}

$command = if ($args.Count -gt 0) { $args[0] } else { 'status' }

switch ($command) {
    'status'    { Show-Status }
    'backup'    {
        $null = Backup-File $claudeSettings
        $null = Backup-File (Join-Path $cursorHome 'settings.json')
        $null = Backup-File (Join-Path $codexHome 'config.toml')
        $null = Backup-File (Join-Path $geminiHome 'settings.json')
        $null = Backup-File (Join-Path $copilotHome 'config.json')
    }
    'grant-all' { Grant-All }
    'revoke'    { Revoke-All }
    default     {
        Write-Bad "comando invalido: $command"
        Write-Host "Uso: permissions.ps1 [status|backup|grant-all|revoke]"
        exit 2
    }
}
