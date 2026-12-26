# test-hooks.ps1 - Os comandos gravados no settings.json rodam no Git Bash, que e quem chama os hooks do Claude Code no Windows
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

function Find-GitBash {
    $pasta = Split-Path -Parent $script:gitReal
    while ($pasta) {
        $bash = Join-Path $pasta 'bin\bash.exe'
        if (Test-Path -LiteralPath $bash) { return $bash }
        $pasta = Split-Path -Parent $pasta
    }
    throw 'Git Bash nao encontrado'
}

function Get-Ganchos($evento) {
    return @((Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json).hooks.$evento | Where-Object { $_ })
}

function Invoke-ComoClaude([string]$comando) {
    $arquivo = Join-Path $sbx.Base 'comando.sh'
    [IO.File]::WriteAllText($arquivo, "$comando`n")
    $env:CLAUDE_PROJECT_DIR = $sbx.Base
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return (@(& $bash $arquivo 2>&1) | ForEach-Object { "$_" }) -join "`n" } finally {
        $ErrorActionPreference = $prev
        $env:CLAUDE_PROJECT_DIR = $projetoAntes
    }
}

$sbx = $null
$projetoAntes = $env:CLAUDE_PROJECT_DIR
$env:MSYS_NO_PATHCONV = $null
try {
    $bash = Find-GitBash
    $sbx = New-SyncSandbox " P&D (1)^$([char]0xE7)"
    Copy-Scripts $sbx 'install-hook.ps1', 'uninstall-hook.ps1', 'skills.ps1'
    foreach ($pasta in 'agent-hooks', 'skills\capybara-using-capybara') {
        $destino = Join-Path $sbx.Raiz $pasta
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destino) | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:repoReal $pasta) -Destination $destino -Recurse
    }
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz 'sync.cmd'), "@echo off`r`necho %* > `"%~dp0rodou.txt`"`r`n")
    $settings = Join-Path $sbx.Home '.claude\settings.json'
    $antigo = @{
        hooks = @{
            SessionStart = @(
                @{ matcher = 'startup'; hooks = @(@{ type = 'command'; command = 'meu.cmd' }) }
                @{ matcher = 'startup'; hooks = @(@{ type = 'command'; command = 'cmd /c "C:\velho\agent-hooks\run-hook.cmd" session-start' }) }
            )
            SessionEnd = @(@{ matcher = '.*'; hooks = @(@{ type = 'command'; command = 'cmd /c "C:\velho\sync.cmd" --background' }) })
        }
    }
    [IO.File]::WriteAllText($settings, ($antigo | ConvertTo-Json -Depth 10))
    $raizBarra = $sbx.Raiz.Replace('\', '/')
    $minhaSkill = Join-Path $sbx.Home '.claude\skills\brainstorming\SKILL.md'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $minhaSkill) | Out-Null
    [IO.File]::WriteAllText($minhaSkill, "---`nname: brainstorming`n---`nminha versao`n")

    $r = Invoke-SyncSandbox $sbx -Script 'install-hook.ps1'
    $fim = @(Get-Ganchos 'SessionEnd')
    Check "install-hook: sai com 0 (veio $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Check 'install-hook: troca o comando antigo em vez de somar' ($fim.Count -eq 1)
    Check "install-hook: entra na pasta e chama o sync.cmd (veio $($fim[0].hooks[0].command))" ($fim[0].hooks[0].command -ceq "cd `"$raizBarra`" && MSYS_NO_PATHCONV=1 cmd.exe /d /c `".\sync.cmd`" --background")
    $saida = Invoke-ComoClaude $fim[0].hooks[0].command
    $marca = Join-Path $sbx.Raiz 'rodou.txt'
    Check "fim de sessao: o sync.cmd roda no Git Bash (saida: $saida)" ((Test-Path -LiteralPath $marca) -and (Get-Content -LiteralPath $marca -Raw) -match '--background')
    Remove-Item -LiteralPath $marca -ErrorAction SilentlyContinue
    $env:MSYS_NO_PATHCONV = '1'
    $saida = Invoke-ComoClaude $fim[0].hooks[0].command
    $env:MSYS_NO_PATHCONV = $null
    Check "fim de sessao com MSYS_NO_PATHCONV ligado: roda do mesmo jeito (saida: $saida)" (Test-Path -LiteralPath $marca)

    $r = Invoke-SyncSandbox $sbx @('install') -Script 'skills.ps1'
    $inicio = @(Get-Ganchos 'SessionStart')
    Check "skills install: sai com 0 (veio $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Check 'skills install: troca o comando antigo e mantem o que e do usuario' ($inicio.Count -eq 2 -and $inicio[0].hooks[0].command -eq 'meu.cmd')
    Check "skills install: entra na pasta e chama o run-hook.cmd (veio $($inicio[-1].hooks[0].command))" ($inicio[-1].hooks[0].command -ceq "cd `"$raizBarra/agent-hooks`" && MSYS_NO_PATHCONV=1 cmd.exe /d /c `".\run-hook.cmd`" session-start")
    Check 'skills install: a skill da pessoa com nome parecido fica' ((Test-Path -LiteralPath $minhaSkill) -and (Get-Content -LiteralPath $minhaSkill -Raw) -match 'minha versao')
    $saida = Invoke-ComoClaude $inicio[-1].hooks[0].command
    $contexto = try { ($saida | ConvertFrom-Json).hookSpecificOutput.additionalContext } catch { '' }
    Check 'inicio de sessao: entrega a skill no campo que o Claude Code le' ($contexto -match 'name: capybara-using-capybara')
    Check 'inicio de sessao: texto com quebra de linha de verdade' ($contexto -match "skills\.\n\nBelow" -and -not $contexto.Contains('\n'))
    $r = Invoke-SyncSandbox $sbx @('status') -Script 'skills.ps1'
    Check 'skills status: reconhece o hook instalado' ($r.Saida -match 'SessionStart: instalado')
    $r = Invoke-SyncSandbox $sbx @('install') -Script 'skills.ps1'
    Check 'skills install de novo: nao duplica' (@(Get-Ganchos 'SessionStart').Count -eq 2)

    $marcaPlugin = Join-Path $sbx.Raiz 'rodou.txt'
    Remove-Item -LiteralPath $marcaPlugin
    $doPlugin = (Get-Content -LiteralPath (Join-Path $sbx.Raiz 'agent-hooks\hooks.json') -Raw | ConvertFrom-Json).hooks.SessionEnd[0].hooks[0].command
    $null = Invoke-ComoClaude $doPlugin.Replace('${CLAUDE_PLUGIN_ROOT}', $raizBarra)
    for ($i = 0; $i -lt 50 -and -not (Test-Path -LiteralPath $marcaPlugin); $i++) { Start-Sleep -Milliseconds 100 }
    Check 'fim de sessao pelo plugin: o sync.cmd roda' (Test-Path -LiteralPath $marcaPlugin)

    $cfg = Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($evento in 'SessionStart', 'SessionEnd') {
        $grupo = @($cfg.hooks.$evento)[-1]
        $grupo.hooks = @($grupo.hooks) + @([PSCustomObject]@{ type = 'command'; command = "junto-$evento.cmd" })
    }
    [IO.File]::WriteAllText($settings, ($cfg | ConvertTo-Json -Depth 10))
    $null = Invoke-SyncSandbox $sbx @('install') -Script 'skills.ps1'
    $null = Invoke-SyncSandbox $sbx -Script 'install-hook.ps1'
    foreach ($evento in 'SessionStart', 'SessionEnd') {
        $comandos = @(Get-Ganchos $evento | ForEach-Object { $_.hooks.command })
        Check "$evento de novo: o comando de outro programa no mesmo grupo fica (veio $($comandos -join ' | '))" ($comandos -contains "junto-$evento.cmd" -and @($comandos -match 'run-hook|sync\.cmd').Count -eq 1)
    }

    $r = Invoke-SyncSandbox $sbx @('uninstall') -Script 'skills.ps1'
    $inicio = @(Get-Ganchos 'SessionStart' | ForEach-Object { $_.hooks.command })
    Check "skills uninstall: tira so o do capybara (ficou $($inicio -join ' | '))" (($inicio -join '|') -eq 'meu.cmd|junto-SessionStart.cmd')
    Check 'skills uninstall: a skill da pessoa continua' (Test-Path -LiteralPath $minhaSkill)
    $r = Invoke-SyncSandbox $sbx -Script 'uninstall-hook.ps1'
    $fim = @(Get-Ganchos 'SessionEnd' | ForEach-Object { $_.hooks.command })
    Check "uninstall-hook: tira so o envio (ficou $($fim -join ' | '))" (($fim -join '|') -eq 'junto-SessionEnd.cmd')
    $cfg = Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json
    $cfg.hooks.PSObject.Properties.Remove('SessionEnd')
    [IO.File]::WriteAllText($settings, ($cfg | ConvertTo-Json -Depth 10))
    $null = Invoke-SyncSandbox $sbx -Script 'install-hook.ps1'
    $r = Invoke-SyncSandbox $sbx -Script 'uninstall-hook.ps1'
    Check 'uninstall-hook: sozinho no grupo, sai o grupo inteiro' (@(Get-Ganchos 'SessionEnd').Count -eq 0)
    [IO.File]::WriteAllText($settings, '')
    $r = Invoke-SyncSandbox $sbx @('install') -Script 'skills.ps1'
    Check "skills install com settings.json vazio (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and @(Get-Ganchos 'SessionStart').Count -eq 1)
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    $env:CLAUDE_PROJECT_DIR = $projetoAntes
    Remove-SyncSandbox $sbx
}
Exit-Suite 'test-hooks'
