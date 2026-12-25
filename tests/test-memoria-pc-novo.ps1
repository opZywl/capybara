# test-memoria-pc-novo.ps1 - PC sem o capybara-memory, com o disco dele fora do ar ou com o sources.json ruim: nada se perde nem vai pro GitHub por engano
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$sbx = $null
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'memoria.ps1', 'install-hook.ps1', 'uninstall-hook.ps1', 'setup.ps1', 'sync.cmd', 'chats.ps1', 'add-project.ps1', 'status.ps1', 'discover.ps1'
    Invoke-GitSbx $sbx.Raiz -c user.name=Teste -c user.email=teste@example.invalid commit -q --allow-empty -m codigo | Out-Null
    $claudeMd = Join-Path $sbx.Home '.claude\CLAUDE.md'
    $sources = Join-Path $sbx.Raiz 'sources.json'
    $acento = Join-Path $sbx.Base "$([char]0xC1)rea de Projetos"
    New-Item -ItemType Directory -Force -Path $acento | Out-Null
    [IO.File]::WriteAllText($claudeMd, 'guardado no GitHub')
    $null = Invoke-SyncSandbox $sbx

    cmd /c rmdir /s /q "$($sbx.Mem)"
    Remove-Item $claudeMd
    $r = Invoke-SyncSandbox $sbx
    Check "sem o capybara-memory: sync falha e diz onde procurou (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'nao encontrado')
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz 'setup.ps1'), 'exit 1')
    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check "PC novo, restauracao falhou: continua desligado e nao envia (ec $($r.Ec))" ($r.Ec -eq 1 -and (Get-Sources $sbx).sync -eq $false -and -not (Test-PushPassa $sbx))
    Copy-Item (Join-Path $repoReal 'setup.ps1') (Join-Path $sbx.Raiz 'setup.ps1') -Force
    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check "PC novo: ligar baixa e restaura (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Test-Path $claudeMd) -and [IO.File]::ReadAllText($claudeMd) -eq 'guardado no GitHub')
    Check 'PC novo: o primeiro envio nao apaga nada do GitHub' ((Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'guardado no GitHub')

    $livre = [char[]](90..68) | Where-Object { -not (Test-Path "${_}:\") } | Select-Object -First 1
    [IO.File]::WriteAllText($sources, '{ "scan_roots": [], "memory_repo": "' + $livre + ':\\memorias" }')
    foreach ($s in 'memoria.ps1', 'status.ps1', 'chats.ps1', 'discover.ps1') {
        $r = Invoke-SyncSandbox $sbx -Script $s
        Check "disco das memorias fora do ar: $s abre (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    }
    $r = Invoke-SyncSandbox $sbx
    Check "disco das memorias fora do ar: sync diz onde procurou (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match "nao encontrado em ${livre}:")

    [IO.File]::WriteAllText((Join-Path $sbx.Raiz 'sources.json'), '{ "scan_roots": [], "sync": "false" }')
    $r = Invoke-SyncSandbox $sbx
    Check "sync entre aspas tambem desliga (ec $($r.Ec))" ($r.Ec -eq 0 -and $r.Saida -match 'desligadas neste PC')

    foreach ($ruim in '{ quebrado', '') {
        [IO.File]::WriteAllText($sources, $ruim)
        $r = Invoke-SyncSandbox $sbx @($acento, '--root', '--no-sync') -Script 'add-project.ps1'
        Check "sources.json ruim ('$ruim'): add-project nao recria o arquivo (ec $($r.Ec))" ($r.Ec -eq 1 -and [IO.File]::ReadAllText($sources) -eq $ruim)
        Reset-ShimSandbox $sbx
        $r = Invoke-SyncSandbox $sbx -ComShim
        Check "sources.json ruim ('$ruim'): na duvida nao envia (ec $($r.Ec))" ($r.Ec -eq 1 -and @(Get-ChamadasGit $sbx).Count -eq 0)
    }
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-memoria-pc-novo'
