# test-permissions.ps1 - permissions.ps1 em uma pasta de usuario de mentira: o que ja estava la continua igual
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$script = Join-Path $script:repoReal 'permissions.ps1'
$base = Join-Path ([IO.Path]::GetTempPath()) ('capybara-perm-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$claude = Join-Path $base '.claude\settings.json'
$cursor = Join-Path $base '.cursor\settings.json'
$codex = Join-Path $base '.codex\config.toml'

function Invoke-Permissions([string]$comando) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $saida = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script $comando 2>&1; $ec = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    return @{ Ec = $ec; Saida = (@($saida) | ForEach-Object { "$_" }) -join "`n" }
}

function Set-Texto([string]$arquivo, [string]$texto) { [IO.File]::WriteAllText($arquivo, $texto) }
function Get-Texto([string]$arquivo) { return [IO.File]::ReadAllText($arquivo) }

$meu = @'
{
  "model": "opus",
  "permissions": { "allow": ["Bash(git:*)"], "deny": [] },
  "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "echo oi" } ] } ] },
  "env": {}
}
'@
$comComentario = "{`n  // meu comentario`n  `"editor.fontSize`": 14`n}`n"

$casaAntes = $env:USERPROFILE
try {
    foreach ($p in '.claude', '.cursor', '.codex') { New-Item -ItemType Directory -Force -Path (Join-Path $base $p) | Out-Null }
    $env:USERPROFILE = $base
    Set-Texto $claude $meu
    Set-Texto $cursor $comComentario
    Set-Texto $codex "model = `"meu`"`n`n[mcp_servers.notas]`ncommand = `"notas`"`n"

    $r = Invoke-Permissions 'status'
    Check "status mostra o modo (ec $($r.Ec))" ($r.Ec -eq 0 -and $r.Saida -match 'allow rules  : 1')

    $r = Invoke-Permissions 'grant-all'
    $d = Get-Texto $claude | ConvertFrom-Json
    Check "grant-all desliga os pedidos do Claude Code (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $d.permissions.defaultMode -eq 'bypassPermissions' -and $d.permissions.allow -contains 'Bash(git:*)' -and $d.permissions.allow -contains 'Bash(*)')
    Check 'os hooks continuam sendo listas' ($d.hooks.SessionStart -is [array] -and $d.hooks.SessionStart[0].hooks -is [array] -and $d.hooks.SessionStart[0].hooks[0].command -eq 'echo oi')
    Check 'o resto continua la, na mesma ordem' (($d.PSObject.Properties.Name -join ',') -eq 'model,permissions,hooks,env' -and $d.model -eq 'opus' -and $d.permissions.deny -is [array])
    Check 'arquivo que nao da para ler fica como estava' ((Get-Texto $cursor) -ceq $comComentario -and $r.Saida -match 'Nao consegui ler .*\.cursor')

    $toml = Get-Texto $codex
    Check "no Codex as chaves entram antes da primeira secao ($toml)" ($toml -match '(?s)\Aapproval_policy = "never"\nsandbox_mode = "workspace-write"\nmodel = "meu"\n\n\[mcp_servers\.notas\]\ncommand = "notas"\n\z')
    $null = Invoke-Permissions 'grant-all'
    Check 'rodar de novo nao repete nada no Codex' ((Get-Texto $codex) -ceq $toml)
    Set-Texto $codex "model = `"meu`"`n`n[mcp_servers.notas]`ncommand = `"notas`"`n`n# Capybara: auto-approve pra rodar sem prompt`napproval_policy = `"auto`"`nsandbox_mode = `"workspace-write`"`n"
    $null = Invoke-Permissions 'grant-all'
    Check 'e o valor errado da versao antiga sai de la' ((Get-Texto $codex).TrimEnd() -ceq $toml.TrimEnd())

    $r = Invoke-Permissions 'revoke'
    $d = Get-Texto $claude | ConvertFrom-Json
    Check "revoke volta a pedir aprovacao (ec $($r.Ec))" ($r.Ec -eq 0 -and $d.permissions.defaultMode -eq 'default' -and (@($d.permissions.allow) -join ',') -eq 'Bash(git:*)' -and $d.hooks.SessionStart[0].hooks -is [array])

    Set-Texto $claude $comComentario
    $antes = @(Get-ChildItem $base -Recurse -File -Force).Count
    $tomlAntes = Get-Texto $codex
    foreach ($comando in 'status', 'grant-all', 'revoke') {
        $r = Invoke-Permissions $comando
        Check "settings do Claude que nao da para ler: $comando nao muda nada (ec $($r.Ec))" ((Get-Texto $claude) -ceq $comComentario -and (Get-Texto $codex) -ceq $tomlAntes -and @(Get-ChildItem $base -Recurse -File -Force).Count -eq $antes -and ($comando -eq 'status') -eq ($r.Ec -eq 0) -and $r.Saida -match 'Nao consegui ler')
    }
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    $env:USERPROFILE = $casaAntes
    if (Test-Path $base) { cmd /c rmdir /s /q "$base" 2>$null }
}

Exit-Suite 'test-permissions'
