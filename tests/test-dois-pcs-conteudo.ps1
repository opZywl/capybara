# test-dois-pcs-conteudo.ps1 - o mesmo arquivo em dois PCs: a versao velha de um nao passa por cima da nova do outro
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')
. (Join-Path $script:repoReal 'lib-paths.ps1')

function Write-Global($pc, [string]$arquivo, [string]$texto) {
    $destino = Join-Path $pc.Home ".claude\$arquivo"
    New-Item -ItemType Directory -Force -Path (Split-Path $destino -Parent) | Out-Null
    [IO.File]::WriteAllText($destino, "$texto`n")
}

function Read-Global($pc, [string]$arquivo) {
    $f = Join-Path $pc.Home ".claude\$arquivo"
    if (Test-Path $f) { return [IO.File]::ReadAllText($f).Trim() }
    return ''
}

function Get-Guardados($pc) { return @(Get-ChildItem (Join-Path $pc.Home '.claude\capybara-antes') -Recurse -File -ErrorAction SilentlyContinue) }

$skill = 'skills\x\SKILL.md'
$sbx = $null
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'setup.ps1', 'update.ps1', 'status.ps1'
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz '.gitignore'), "logs/`nsources.json`n")
    Invoke-GitSbx $sbx.Base init -q --bare "$($sbx.Raiz).git" | Out-Null
    Invoke-GitSbx $sbx.Raiz add -- . | Out-Null
    Invoke-GitSbx $sbx.Raiz -c user.name=Teste -c user.email=teste@example.invalid commit -q -m codigo | Out-Null
    Invoke-GitSbx $sbx.Raiz push -q origin main | Out-Null
    $loja = Join-Path $sbx.Base 'proj\loja'
    New-Item -ItemType Directory -Force -Path $loja | Out-Null
    $nota = "projects\$(Get-EncodedName $loja)\memory\nota.md"

    Write-Global $sbx 'CLAUDE.md' 'regras 1'
    Write-Global $sbx $skill 'skill 1'
    Write-Global $sbx 'skills\so-minha\SKILL.md' 'minha 1'
    Write-Global $sbx $nota 'nota 1'
    $null = Invoke-SyncSandbox $sbx

    $pc2 = $sbx.Clone()
    $pc2.Raiz = Join-Path $sbx.Base 'pc2\capybara'
    $pc2.Mem = Join-Path $sbx.Base 'pc2\capybara-memory'
    $pc2.Home = Join-Path $sbx.Base 'pc2\home'
    $pc2.Logs = Join-Path $pc2.Raiz 'logs'
    New-Item -ItemType Directory -Force -Path (Join-Path $pc2.Home '.claude') | Out-Null
    Invoke-GitSbx $sbx.Base clone -q -b main "$($sbx.Raiz).git" $pc2.Raiz | Out-Null
    Copy-Item (Join-Path $sbx.Raiz 'sources.json') $pc2.Raiz
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $pc2.Mem | Out-Null
    $r = Invoke-SyncSandbox $pc2 -Script 'setup.ps1'
    Check "PC 2 recebe o que o PC 1 guardou (ec $($r.Ec))" ($r.Ec -eq 0 -and (Read-Global $pc2 'CLAUDE.md') -eq 'regras 1' -and (Read-Global $pc2 $skill) -eq 'skill 1' -and (Read-Global $pc2 $nota) -eq 'nota 1')

    Write-Global $sbx 'CLAUDE.md' 'regras 2'
    Write-Global $sbx $skill 'skill 2'
    Write-Global $sbx $nota 'nota 2'
    $null = Invoke-SyncSandbox $sbx
    $r = Invoke-SyncSandbox $pc2
    Check "PC 2 nao mexeu em nada: o envio dele nao desfaz o do PC 1 (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'regras 2' -and (Get-NoOrigin $sbx 'backups/global/skills/x/SKILL.md') -eq 'skill 2')
    Check 'a memoria do projeto tambem nao volta para a versao velha' ((Get-NoOrigin $sbx 'backups/projects/loja/memory/nota.md') -eq 'nota 2')
    Check 'PC 2 fica sabendo que tem versao nova, e como trazer' ($r.Saida -match '3 arquivo\(s\) mudaram em outro PC.*update\.cmd')
    $r = Invoke-SyncSandbox $pc2 @('--check-only')
    Check "isso nao conta como coisa por enviar (ec $($r.Ec))" ($r.Ec -eq 0)

    Write-Global $pc2 'skills\so-minha\SKILL.md' 'minha 2, do PC 2'
    $r = Invoke-SyncSandbox $pc2 -Script 'update.ps1'
    Check "update no PC 2: traz o que mudou no PC 1 (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Read-Global $pc2 'CLAUDE.md') -eq 'regras 2' -and (Read-Global $pc2 $skill) -eq 'skill 2' -and (Read-Global $pc2 $nota) -eq 'nota 2')
    Check 'update no PC 2: envia antes o que mudou nele' ((Read-Global $pc2 'skills\so-minha\SKILL.md') -eq 'minha 2, do PC 2' -and (Get-NoOrigin $sbx 'backups/global/skills/so-minha/SKILL.md') -eq 'minha 2, do PC 2')
    Check 'update: nada sobra em capybara-antes, porque nada se perdeu' ((Get-Guardados $pc2).Count -eq 0)

    Write-Global $pc2 'CLAUDE.md' 'regras 3, ainda nao enviadas'
    $r = Invoke-SyncSandbox $pc2 -Script 'setup.ps1'
    Check "setup sem enviar antes: nao desfaz o que so mudou aqui, e avisa (ec $($r.Ec))" ((Read-Global $pc2 'CLAUDE.md') -eq 'regras 3, ainda nao enviadas' -and $r.Saida -match 'Ficaram como estao')
    $null = Invoke-SyncSandbox $pc2
    Check 'e o envio seguinte leva' ((Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'regras 3, ainda nao enviadas')

    Write-Global $sbx 'CLAUDE.md' 'regras 4 do PC 1'
    $r = Invoke-SyncSandbox $sbx
    Check 'mudou nos dois: vale o ultimo que enviou' ((Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'regras 4 do PC 1')
    Check 'mudou nos dois: a outra versao continua no historico' ("$(Invoke-GitSbx $sbx.Origin log -p --all)" -match 'regras 3, ainda nao enviadas')

    $null = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Remove-Item (Join-Path $sbx.Home '.claude\skills\so-minha') -Recurse -Force
    $null = Invoke-SyncSandbox $sbx
    $null = Invoke-SyncSandbox $pc2
    Check 'apagado de proposito no PC 1: o PC 2 nao manda de volta, e a dele continua' (-not (Get-NoOrigin $sbx 'backups/global/skills/so-minha/SKILL.md') -and (Read-Global $pc2 'skills\so-minha\SKILL.md'))

    Write-Global $pc2 $skill 'skill 3 do PC 2'
    $null = Invoke-SyncSandbox $pc2
    Remove-Item (Join-Path $sbx.Home '.claude\skills\x') -Recurse -Force
    $null = Invoke-SyncSandbox $sbx
    Check 'apagado no PC 1, mas mudado depois no PC 2: continua na copia' ((Get-NoOrigin $sbx 'backups/global/skills/x/SKILL.md') -eq 'skill 3 do PC 2')

    $null = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Remove-Item (Join-Path $pc2.Home '.claude\capybara-enviados.txt')
    Write-Global $sbx $skill 'skill 4 do PC 1'
    $null = Invoke-SyncSandbox $sbx
    $null = Invoke-SyncSandbox $pc2
    Check 'vindo de uma versao sem a lista: a velha que a copia ja teve nao passa por cima' ((Get-NoOrigin $sbx 'backups/global/skills/x/SKILL.md') -eq 'skill 4 do PC 1')

    Remove-Item (Join-Path $sbx.Home '.claude') -Recurse -Force
    New-Item -ItemType Directory -Force -Path (Join-Path $sbx.Home '.claude') | Out-Null
    $r = Invoke-SyncSandbox $sbx
    Check "pasta .claude apagada: a copia continua inteira (ec $($r.Ec))" ((Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -and (Get-NoOrigin $sbx 'backups/global/skills/x/SKILL.md'))
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-dois-pcs-conteudo'
