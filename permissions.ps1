# permissions.ps1 - Mostra ou muda o que as IAs podem fazer sem pedir aprovacao
#
# Subcomandos:
#   status      mostra o estado atual sem mudar nada
#   backup      so copia os arquivos de configuracao
#   grant-all   desliga os pedidos de aprovacao no Claude Code, e no Cursor, Codex, Gemini e Copilot se existirem
#   revoke      volta o Claude Code para o modo que pede aprovacao
#
# CUIDADO: depois do grant-all o Claude Code roda comando e edita arquivo sem perguntar.
# Cada arquivo ganha antes uma copia .bak-AAAAMMDD-HHMMSS. O que nao da para ler fica como esta.

$ErrorActionPreference = 'Stop'
if ($env:CAPYBARA_PAINEL) { try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {} }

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
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
    $bak = "$path.bak-$ts"
    Copy-Item -LiteralPath $path -Destination $bak -Force
    Write-Ok "backup: $bak"
    return $bak
}

function ConvertTo-Dicionario($value) {
    if ($null -eq $value) { return $null }
    if ($value -is [System.Management.Automation.PSCustomObject]) {
        $dic = [ordered]@{}
        foreach ($prop in $value.PSObject.Properties) { $dic[$prop.Name] = ConvertTo-Dicionario $prop.Value }
        return $dic
    }
    if ($value -is [array]) {
        $itens = [System.Collections.ArrayList]::new()
        foreach ($item in $value) { [void]$itens.Add((ConvertTo-Dicionario $item)) }
        return , $itens.ToArray()
    }
    return $value
}

# Devolve $null quando o arquivo existe e nao da para ler. Gravar por cima apagaria tudo o que esta nele.
# O PowerShell 7 le JSON com comentario, e os comentarios sumiriam na gravacao: la quem decide e o JsonDocument
function Read-Config($path) {
    if (-not (Test-Path -LiteralPath $path)) { return [ordered]@{} }
    $raw = [System.IO.File]::ReadAllText($path)
    if (-not $raw.Trim()) { return [ordered]@{} }
    $obj = $null
    try {
        if ('System.Text.Json.JsonDocument' -as [type]) { [System.Text.Json.JsonDocument]::Parse($raw, [System.Text.Json.JsonDocumentOptions]::new()).Dispose() }
        $obj = ConvertFrom-Json -InputObject $raw
    } catch {}
    if ($obj -isnot [System.Management.Automation.PSCustomObject]) {
        Write-Warn "Nao consegui ler $path (comentario, virgula sobrando ou arquivo cortado). Ele ficou como estava."
        return $null
    }
    return ConvertTo-Dicionario $obj
}

function Save-Json($path, $obj) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $json = ($obj | ConvertTo-Json -Depth 30)
    [System.IO.File]::WriteAllText($path, $json, $utf8NoBom)
}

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
    if (Test-Path -LiteralPath $claudeSettings) {
        $cfg = Read-Config $claudeSettings
        if ($null -eq $cfg) { $cfg = @{ permissions = @{ defaultMode = '?' } } }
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
    $cfg = Read-Config $claudeSettings
    if ($null -eq $cfg) {
        Write-Bad "Nada foi mudado em nenhuma IA. Arrume o settings.json do Claude Code e rode de novo."
        exit 1
    }
    $bak = Backup-File $claudeSettings
    if (-not $cfg.permissions) { $cfg.permissions = [ordered]@{} }

    $cfg.permissions.defaultMode = 'bypassPermissions'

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
    $cfg = Read-Config $settingsPath
    if ($null -eq $cfg) { return }
    $null = Backup-File $settingsPath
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
    # Depois do primeiro [titulo] a chave valeria so para aquela secao, por isso entra no comeco.
    # A versao antiga daqui gravava no fim, com um valor que o Codex recusa
    $atual = if (Test-Path -LiteralPath $cfgPath) { [System.IO.File]::ReadAllText($cfgPath) } else { '' }
    $texto = $atual -replace '(?m)^# Capybara: auto-approve[^\n]*\napproval_policy = "auto"\r?\nsandbox_mode = "workspace-write"(\r?\n|\z)', ''
    $comeco = ($texto -split '(?m)^[ \t]*\[', 2)[0]
    $novas = ''
    if ($comeco -notmatch '(?m)^[ \t]*approval_policy[ \t]*=') { $novas += "approval_policy = `"never`"`n" }
    if ($comeco -notmatch '(?m)^[ \t]*sandbox_mode[ \t]*=') { $novas += "sandbox_mode = `"workspace-write`"`n" }
    if ($novas + $texto -ceq $atual) {
        Write-Ok "Codex CLI: o config.toml ja diz quando pedir aprovacao, ficou como estava"
        return
    }
    $null = Backup-File $cfgPath
    [System.IO.File]::WriteAllText($cfgPath, $novas + $texto, $utf8NoBom)
    Write-Ok "Codex CLI: nao pede aprovacao, e so escreve na pasta do projeto"
}

function Grant-AllGemini {
    $settingsPath = Join-Path $geminiHome 'settings.json'
    if (-not (Test-Path $geminiHome)) {
        Write-Warn "Gemini CLI nao instalado (~/.gemini ausente) - pulando"
        return
    }
    Write-Info "Aplicando auto-accept no Gemini CLI..."
    $cfg = Read-Config $settingsPath
    if ($null -eq $cfg) { return }
    $null = Backup-File $settingsPath
    $cfg['autoAccept'] = $true
    if (-not $cfg['toolPermissions']) { $cfg['toolPermissions'] = [ordered]@{} }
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
    $cfg = Read-Config $cfgPath
    if ($null -eq $cfg) { return }
    $null = Backup-File $cfgPath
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
    if (Test-Path -LiteralPath $claudeSettings) {
        $cfg = Read-Config $claudeSettings
        if ($null -eq $cfg) { exit 1 }
        $null = Backup-File $claudeSettings
        if ($cfg.permissions) {
            $cfg.permissions.defaultMode = 'default'
            $cfg.permissions.allow = @($cfg.permissions.allow | Where-Object { $_ -and $capybaraAllowList -notcontains $_ })
        }
        Save-Json $claudeSettings $cfg
        Write-Ok "Claude Code: defaultMode=default e saem as regras que o grant-all pos em allow. As suas ficam"
    }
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
