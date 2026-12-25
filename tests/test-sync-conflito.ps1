# test-sync-conflito.ps1 - dois PCs mudaram a mesma memoria: o sync parte do GitHub, guarda os commits daqui num ramo e envia
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

function Set-Rede([bool]$ligada) {
    if ($ligada) { Invoke-GitSbx $sbx.Mem config --unset remote.origin.pushurl | Out-Null }
    else { Invoke-GitSbx $sbx.Mem config remote.origin.pushurl (Join-Path $sbx.Base 'sem-rede.git') | Out-Null }
}

$sbx = $null
try {
    $sbx = New-SyncSandbox
    $claudeMd = Join-Path $sbx.Home '.claude\CLAUDE.md'
    [IO.File]::WriteAllText($claudeMd, "daqui 1`n")
    $r = Invoke-SyncSandbox $sbx
    Check "primeiro envio (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'daqui 1')

    $outro = Join-Path $sbx.Base 'outro'
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $outro | Out-Null
    Invoke-GitSbx $outro config user.name Outro | Out-Null
    Invoke-GitSbx $outro config user.email outro@example.invalid | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $outro 'backups\projects\outro\memory') | Out-Null
    [IO.File]::WriteAllText((Join-Path $outro 'backups\projects\outro\memory\x.md'), "so no outro`n")
    [IO.File]::WriteAllText((Join-Path $outro 'backups\global\CLAUDE.md'), "do outro`n")
    Invoke-GitSbx $outro add -- backups | Out-Null
    Invoke-GitSbx $outro commit -q -m 'do outro PC' | Out-Null
    Invoke-GitSbx $outro push -q origin main | Out-Null

    Set-Rede $false
    [IO.File]::WriteAllText($claudeMd, "daqui 2`n")
    $r = Invoke-SyncSandbox $sbx @('--no-pull')
    Check "sem rede: o commit fica guardado e o sync avisa (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'Push falhou')
    $preso = "$(Invoke-GitSbx $sbx.Mem rev-parse HEAD)"
    Set-Rede $true
    [IO.File]::WriteAllText($claudeMd, "daqui 3`n")
    [IO.File]::WriteAllText((Join-Path $sbx.Mem 'README.md'), "mexido na mao`n")

    $r = Invoke-SyncSandbox $sbx
    Check "conflito: o sync termina e envia (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Check 'conflito: a memoria deste PC chega no GitHub' ((Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'daqui 3')
    Check 'conflito: a do outro PC continua la' ((Get-NoOrigin $sbx 'backups/projects/outro/memory/x.md') -eq 'so no outro')
    Check 'conflito: nao deixa rebase pela metade' (-not (Test-Path (Join-Path $sbx.Mem '.git\rebase-merge')) -and "$(Invoke-GitSbx $sbx.Mem symbolic-ref --short HEAD)" -eq 'main')
    $ramo = "$(Invoke-GitSbx $sbx.Mem for-each-ref '--format=%(refname:short)' 'refs/heads/conflito-*')"
    Check 'conflito: os commits daqui ficam guardados num ramo' ($ramo -and "$(Invoke-GitSbx $sbx.Mem rev-parse $ramo)" -eq $preso)
    Check 'conflito: diz o nome do ramo' ($ramo -and $r.Saida -match [regex]::Escape($ramo))
    Check 'conflito: o que estava mexido na mao vai pro stash' ("$(Invoke-GitSbx $sbx.Mem show 'stash@{0}:README.md')" -eq 'mexido na mao')

    Set-Rede $false
    [IO.File]::WriteAllText($claudeMd, "daqui 4`n")
    $r = Invoke-SyncSandbox $sbx
    Check "sem rede de novo: falha (ec $($r.Ec))" ($r.Ec -eq 1)
    $r = Invoke-SyncSandbox $sbx
    Check "commit parado e rede fora: nao diz que esta tudo certo (ec $($r.Ec))" ($r.Ec -eq 1 -and @(Get-SyncLog $sbx)[-1] -match 'ERRO push')
    Set-Rede $true
    $r = Invoke-SyncSandbox $sbx
    Check "commit parado vai no sync seguinte, mesmo sem novidade (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'daqui 4')

    Copy-Scripts $sbx 'update.ps1', 'setup.ps1', 'status.ps1'
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz '.gitignore'), "logs/`nsources.json`n")
    Invoke-GitSbx $sbx.Base init -q --bare "$($sbx.Raiz).git" | Out-Null
    Invoke-GitSbx $sbx.Raiz add -- . | Out-Null
    Invoke-GitSbx $sbx.Raiz -c user.name=Teste -c user.email=teste@example.invalid commit -q -m codigo | Out-Null
    Invoke-GitSbx $sbx.Raiz push -q origin main | Out-Null
    function Set-DoisMudaram($la, $aqui) {
        Invoke-GitSbx $outro pull -q --rebase origin main | Out-Null
        [IO.File]::WriteAllText((Join-Path $outro 'backups\global\CLAUDE.md'), "$la`n")
        Invoke-GitSbx $outro commit -q -m $la -- backups | Out-Null
        Invoke-GitSbx $outro push -q origin main | Out-Null
        Set-Rede $false
        [IO.File]::WriteAllText($claudeMd, "$aqui`n")
        $null = Invoke-SyncSandbox $sbx @('--no-pull')
    }

    Set-DoisMudaram 'do outro 5' 'daqui 5'
    $r = Invoke-SyncSandbox $sbx -Script 'update.ps1'
    Check "update com conflito e sem rede: para antes do setup (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'Parei antes do setup' -and [IO.File]::ReadAllText($claudeMd) -eq "daqui 5`n")
    Set-Rede $true
    $null = Invoke-SyncSandbox $sbx
    Set-DoisMudaram 'do outro 6' 'daqui 6'
    Set-Rede $true
    $r = Invoke-SyncSandbox $sbx -Script 'update.ps1'
    Check "update com conflito: junta e termina, sem marca de conflito no CLAUDE.md (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and [IO.File]::ReadAllText($claudeMd) -eq "daqui 6`n" -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'daqui 6')
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-sync-conflito'
