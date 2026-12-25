# test-sync-dois-pcs.ps1 - PC formatado, dois PCs e envio interrompido: so some da copia o que foi apagado de proposito
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

function Write-Global($pc, [string]$arquivo, [string]$texto) {
    $destino = Join-Path $pc.Home ".claude\$arquivo"
    New-Item -ItemType Directory -Force -Path (Split-Path $destino -Parent) | Out-Null
    [IO.File]::WriteAllText($destino, "$texto`n")
}

function Remove-Global($pc, [string]$arquivo) { Remove-Item (Join-Path $pc.Home ".claude\$arquivo") -Recurse -Force }
function Test-Global($pc, [string]$arquivo) { return (Test-Path (Join-Path $pc.Home ".claude\$arquivo")) }
function Get-Copia { return (@(Invoke-GitSbx $sbx.Origin ls-tree -r --name-only main -- backups/global) -replace '^backups/global/', '' | Where-Object { $_ -ne 'settings.json' } | Sort-Object) -join ' ' }

function Reset-Pc($pc) {
    cmd /c rmdir /s /q "$($pc.Mem)"
    cmd /c rmdir /s /q "$(Join-Path $pc.Home '.claude')"
    New-Item -ItemType Directory -Force -Path (Join-Path $pc.Home '.claude') | Out-Null
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $pc.Mem | Out-Null
}

$sbx = $null
try {
    $sbx = New-SyncSandbox
    $scripts = 'memoria.ps1', 'install-hook.ps1', 'uninstall-hook.ps1', 'setup.ps1', 'sync.cmd'
    Copy-Scripts $sbx $scripts
    Write-Global $sbx 'CLAUDE.md' 'minhas regras'
    Write-Global $sbx 'skills\x\SKILL.md' 'x'
    Write-Global $sbx 'skills\y\SKILL.md' 'y'
    Write-Global $sbx 'agents\a.md' 'a'
    $r = Invoke-SyncSandbox $sbx
    $tudo = 'agents/a.md CLAUDE.md skills/x/SKILL.md skills/y/SKILL.md'
    Check "primeiro envio leva tudo (ec $($r.Ec), copia: $(Get-Copia))" ($r.Ec -eq 0 -and (Get-Copia) -eq $tudo)
    Check 'primeiro envio anota o que mandou' (Test-Global $sbx 'capybara-enviados.txt')

    Reset-Pc $sbx
    $r = Invoke-SyncSandbox $sbx
    Check "PC formatado com o mesmo nome, sync direto: nao apaga nada (ec $($r.Ec), copia: $(Get-Copia))" ($r.Ec -eq 0 -and (Get-Copia) -eq $tudo)

    Reset-Pc $sbx
    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check "PC formatado com o mesmo nome, ligar: traz tudo de volta (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Test-Global $sbx 'CLAUDE.md') -and (Test-Global $sbx 'skills\y\SKILL.md') -and (Test-Global $sbx 'agents\a.md'))
    Check "PC formatado com o mesmo nome, ligar: a copia continua inteira ($(Get-Copia))" ((Get-Copia) -like "*$($tudo -replace ' ', '*')*")
    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check 'ligar de novo: nao restaura outra vez' ($r.Ec -eq 0 -and $r.Saida -notmatch 'Primeira vez neste PC')

    Remove-Global $sbx 'skills\y'
    $r = Invoke-SyncSandbox $sbx
    Check "apagou de proposito: sai da copia so o que foi apagado ($(Get-Copia))" ((Get-Copia) -eq 'agents/a.md CLAUDE.md skills/x/SKILL.md')

    $pc2 = $sbx.Clone()
    $pc2.Raiz = Join-Path $sbx.Base 'pc2\capybara'
    $pc2.Mem = Join-Path $sbx.Base 'pc2\capybara-memory'
    $pc2.Home = Join-Path $sbx.Base 'pc2\home'
    $pc2.Logs = Join-Path $pc2.Raiz 'logs'
    New-Item -ItemType Directory -Force -Path $pc2.Raiz, (Join-Path $pc2.Home '.claude') | Out-Null
    Copy-Item (Join-Path $sbx.Raiz '*') $pc2.Raiz -Recurse -Exclude logs
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $pc2.Mem | Out-Null
    Write-Global $pc2 'skills\w\SKILL.md' 'w'
    Write-Global $pc2 'agents\b.md' 'b'
    $r = Invoke-SyncSandbox $pc2
    $dois = 'agents/a.md agents/b.md CLAUDE.md skills/w/SKILL.md skills/x/SKILL.md'
    Check "segundo PC: soma o dele e nao tira o do primeiro (ec $($r.Ec), copia: $(Get-Copia))" ($r.Ec -eq 0 -and (Get-Copia) -eq $dois)
    $r = Invoke-SyncSandbox $sbx
    Check "primeiro PC de novo: nao tira o do segundo ($(Get-Copia))" ((Get-Copia) -eq $dois)
    Remove-Global $pc2 'agents'
    $r = Invoke-SyncSandbox $pc2
    Check "pasta inteira apagada no segundo PC: sai so o que era dele ($(Get-Copia))" ((Get-Copia) -eq 'agents/a.md CLAUDE.md skills/w/SKILL.md skills/x/SKILL.md')

    Remove-Global $sbx 'capybara-enviados.txt'
    Remove-Global $sbx 'skills\x'
    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "veio de uma versao sem a lista: --check-only nao acusa diferenca nem cria a lista (ec $($r.Ec))" ($r.Ec -eq 0 -and -not (Test-Global $sbx 'capybara-enviados.txt'))
    $r = Invoke-SyncSandbox $sbx
    Check "veio de uma versao sem a lista: na duvida, nao apaga ($(Get-Copia))" ((Get-Copia) -match 'skills/x/' -and (Test-Global $sbx 'capybara-enviados.txt'))
    Remove-Global $sbx 'CLAUDE.md'
    $r = Invoke-SyncSandbox $sbx
    Check "depois disso apagar volta a valer ($(Get-Copia))" ((Get-Copia) -eq 'agents/a.md skills/w/SKILL.md skills/x/SKILL.md')

    $trava = Join-Path $sbx.Mem '.git\hooks\pre-commit'
    New-Item -ItemType Directory -Force -Path (Split-Path $trava -Parent) | Out-Null
    Invoke-GitSbx $sbx.Mem config core.hooksPath .git/hooks | Out-Null
    [IO.File]::WriteAllText($trava, "#!/bin/sh`nexit 1`n")
    Write-Global $sbx 'commands\c.md' 'c'
    $r = Invoke-SyncSandbox $sbx
    Check "commit falhou: avisa (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'Commit falhou')
    $r = Invoke-SyncSandbox $sbx
    Check "commit continua falhando: nao diz que esta tudo certo (ec $($r.Ec))" ($r.Ec -eq 1)
    Remove-Item $trava
    $r = Invoke-SyncSandbox $sbx
    Check "commit que falhou vai no envio seguinte, mesmo sem novidade (ec $($r.Ec), copia: $(Get-Copia))" ($r.Ec -eq 0 -and (Get-Copia) -match 'commands/c\.md')

    $vazio = Join-Path $sbx.Base 'vazio.git'
    Invoke-GitSbx $sbx.Base init -q --bare $vazio | Out-Null
    cmd /c rmdir /s /q "$($sbx.Mem)"
    $r = Invoke-SyncSandbox $sbx @('ligar', "$vazio-errado") -Script 'memoria.ps1'
    Check "ligar com endereco errado: diz o que fazer (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'SEU-USUARIO/capybara-memory\.git')
    $r = Invoke-SyncSandbox $sbx @('ligar', $vazio) -Script 'memoria.ps1'
    $sbx.Origin = $vazio
    Check "ligar com o endereco de um repositorio vazio: o primeiro envio chega (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -notmatch 'falhou|LFS' -and (Get-Copia) -match 'commands/c\.md')
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-sync-dois-pcs'
