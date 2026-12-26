# test-dois-pcs-casos.ps1 - dois PCs, casos em que a copia ficava para tras ou algo sumia sem aviso
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')
. (Join-Path $script:repoReal 'lib-paths.ps1')

function Write-Arquivo([string]$destino, [string]$texto) {
    New-Item -ItemType Directory -Force -Path (Split-Path $destino -Parent) | Out-Null
    [IO.File]::WriteAllText($destino, "$texto`n")
}
function Write-Global($pc, [string]$arquivo, [string]$texto) { Write-Arquivo (Join-Path $pc.Home ".claude\$arquivo") $texto }
function Read-Global($pc, [string]$arquivo) {
    $f = Join-Path $pc.Home ".claude\$arquivo"
    if (Test-Path -LiteralPath $f) { return [IO.File]::ReadAllText($f).Trim() }
    return ''
}
function Remove-Global($pc, [string]$arquivo) { Remove-Item -LiteralPath (Join-Path $pc.Home ".claude\$arquivo") -Recurse -Force }

$sbx = $null
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'setup.ps1', 'restore.ps1'
    $loja = Join-Path $sbx.Base 'proj\loja'
    New-Item -ItemType Directory -Force -Path $loja | Out-Null
    $cfg = [ordered]@{ scan_roots = @((Join-Path $sbx.Base 'proj')); extra_projects = @{}; chat_projects = @('loja') }
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz 'sources.json'), ($cfg | ConvertTo-Json))
    $daLoja = "projects\$(Get-EncodedName $loja)"
    $nota = "$daLoja\memory\nota.md"
    $funda = "$daLoja\memory\sub\funda.md"
    $conversa = "$daLoja\conversa.jsonl"
    $naCopia = 'backups/projects/loja'

    Write-Global $sbx 'CLAUDE.md' 'regras 1'
    Write-Global $sbx 'settings.json' '{"a":1}'
    Write-Global $sbx 'agents\unico.md' 'agente'
    Write-Global $sbx $funda 'nota em subpasta'
    Write-Global $sbx $conversa 'linha 1'
    Write-Arquivo (Join-Path $loja '.claude\skills\da-loja\SKILL.md') 'skill da loja'
    $r = Invoke-SyncSandbox $sbx
    Check "PC 1 envia (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-NoOrigin $sbx "$naCopia/memory/sub/funda.md") -eq 'nota em subpasta')

    $pc2 = $sbx.Clone()
    $pc2.Raiz = Join-Path $sbx.Base 'pc2\capybara'
    $pc2.Mem = Join-Path $sbx.Base 'pc2\capybara-memory'
    $pc2.Home = Join-Path $sbx.Base 'pc2\home'
    $pc2.Logs = Join-Path $pc2.Raiz 'logs'
    New-Item -ItemType Directory -Force -Path $pc2.Raiz, (Join-Path $pc2.Home '.claude') | Out-Null
    Copy-Item (Join-Path $sbx.Raiz '*') $pc2.Raiz -Recurse -Exclude logs
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $pc2.Mem | Out-Null
    $r = Invoke-SyncSandbox $pc2 -Script 'setup.ps1'
    Check "memoria em subpasta chega ao PC 2 (ec $($r.Ec): $($r.Saida))" ((Read-Global $pc2 $funda) -eq 'nota em subpasta')
    Remove-Global $pc2 "$daLoja\memory"
    $r = Invoke-SyncSandbox $pc2 @('loja') -Script 'restore.ps1'
    Check "restore traz a subpasta de volta (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Read-Global $pc2 $funda) -eq 'nota em subpasta')

    Write-Global $sbx $conversa "linha 1`nlinha 2`nlinha 3"
    $null = Invoke-SyncSandbox $sbx
    $null = Invoke-SyncSandbox $pc2
    Check 'conversa guardada nao volta para a versao curta do outro PC' ((Get-NoOrigin $sbx "$naCopia/chats/conversa.jsonl") -eq "linha 1`nlinha 2`nlinha 3")
    Write-Global $pc2 $conversa "linha 1`nlinha 2`nlinha 3`nlinha 4"
    $null = Invoke-SyncSandbox $pc2
    Check 'e a que cresceu no PC 2 vai para a copia' ((Get-NoOrigin $sbx "$naCopia/chats/conversa.jsonl") -match 'linha 4')

    Write-Global $pc2 'settings.json' '{"b":2}'
    $null = Invoke-SyncSandbox $pc2
    $r = Invoke-SyncSandbox $sbx
    Check "settings.json diferente em cada PC nao vira aviso de arquivo novo ($($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -notmatch 'mudaram em outro PC')

    Remove-Global $sbx 'agents\unico.md'
    $null = Invoke-SyncSandbox $sbx
    Check 'agente apagado sai da copia mesmo quando era o ultimo da pasta' (-not (Get-NoOrigin $sbx 'backups/global/agents/unico.md'))
    $null = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Check 'e nao volta no setup' (-not (Read-Global $sbx 'agents\unico.md'))
    $null = Invoke-SyncSandbox $pc2
    Check 'nem e reenviado pelo PC 2, que ainda tem o dele' (-not (Get-NoOrigin $sbx 'backups/global/agents/unico.md') -and (Read-Global $pc2 'agents\unico.md'))

    Remove-Item (Join-Path $loja '.claude') -Recurse -Force
    $null = Invoke-SyncSandbox $sbx
    Check 'projeto baixado de novo, sem a pasta .claude: a skill dele continua na copia' ((Get-NoOrigin $sbx "$naCopia/skills/da-loja/SKILL.md") -eq 'skill da loja')

    Write-Global $sbx $nota 'escrita no PC 1, sem internet'
    Invoke-GitSbx $sbx.Mem remote set-url origin "$($sbx.Origin)-fora" | Out-Null
    $r = Invoke-SyncSandbox $sbx
    Check "sem internet, o envio avisa que nao subiu (ec $($r.Ec))" ($r.Ec -ne 0)
    Invoke-GitSbx $sbx.Mem remote set-url origin $sbx.Origin | Out-Null
    Write-Global $pc2 $nota 'escrita no PC 2'
    $null = Invoke-SyncSandbox $pc2
    $r = Invoke-SyncSandbox $sbx
    Check "nota nova que nao tinha subido vai no envio seguinte (ec $($r.Ec): $($r.Saida))" ((Get-NoOrigin $sbx "$naCopia/memory/nota.md") -eq 'escrita no PC 1, sem internet')
    Check 'e a do outro PC continua no historico' ("$(Invoke-GitSbx $sbx.Origin log -p --all)" -match 'escrita no PC 2')
    $null = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Check 'e o setup nao troca a nota deste PC' ((Read-Global $sbx $nota) -eq 'escrita no PC 1, sem internet')

    Write-Global $sbx 'CLAUDE.md' 'regras 2'
    $lock = Join-Path $sbx.Mem '.git\index.lock'
    [IO.File]::WriteAllText($lock, '')
    $r = Invoke-SyncSandbox $sbx
    Check "git add recusado: sai com erro e diz que nada foi (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match 'git add falhou, nada foi enviado')
    Remove-Item $lock -Force
    $r = Invoke-SyncSandbox $sbx
    Check "e o envio seguinte leva (ec $($r.Ec))" ($r.Ec -eq 0 -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'regras 2')
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-dois-pcs-casos'
