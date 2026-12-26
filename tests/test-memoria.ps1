# test-memoria.ps1 - memoria.ps1 liga e desliga o envio: desligado, nada e copiado, commitado, enviado nem restaurado
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$sbx = $null
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'memoria.ps1', 'install-hook.ps1', 'uninstall-hook.ps1', 'snapshot.ps1', 'setup.ps1', 'sync.cmd', 'restore.ps1', 'chats.ps1', 'add-project.ps1', 'status.ps1'
    $settings = Join-Path $sbx.Home '.claude\settings.json'
    $claudeMd = Join-Path $sbx.Home '.claude\CLAUDE.md'
    $sources = Join-Path $sbx.Raiz 'sources.json'
    $regra = "Read($([char]0xC1)rea de Trabalho)"
    [IO.File]::WriteAllText($settings, '{"model":"x","permissions":{"allow":["' + $regra + '"]},"hooks":{"SessionEnd":[{"matcher":".*","hooks":[{"type":"command","command":"cmd /c \"C:\\velho\\sync.cmd\" --background"}]}]}}')

    $r = Invoke-SyncSandbox $sbx @('desligar') -Script 'memoria.ps1'
    Check "desligar: sai com 0 (veio $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Check 'desligar: grava sync false e mantem o resto do sources.json' ((Get-Sources $sbx).sync -eq $false -and @((Get-Sources $sbx).scan_roots).Count -eq 1)
    Check 'desligar: sources.json sem BOM, o widget le esse arquivo' ([IO.File]::ReadAllBytes((Join-Path $sbx.Raiz 'sources.json'))[0] -eq 0x7B)
    Check 'desligar: tira o hook de envio' ((Get-Content $settings -Raw) -notmatch 'sync\.cmd')
    $cfg = Get-Content $settings -Raw -Encoding UTF8 | ConvertFrom-Json
    Check 'desligar: mantem o resto do settings.json, com os acentos' ($cfg.model -eq 'x' -and $cfg.permissions.allow[0] -eq $regra)
    Check 'desligar: settings.json sem BOM' ([IO.File]::ReadAllBytes($settings)[0] -eq 0x7B)
    Check 'desligar: o git recusa push ate na mao' (-not (Test-PushPassa $sbx))

    $origin = Get-CommitsOrigin $sbx
    foreach ($modo in @(), @('--background'), @('--pull-first')) {
        Reset-ShimSandbox $sbx
        $r = Invoke-SyncSandbox $sbx $modo -ComShim
        Check "desligado, sync $($modo): sai com 0 e nao chama git (ec $($r.Ec), $(@(Get-ChamadasGit $sbx).Count) chamada(s))" ($r.Ec -eq 0 -and @(Get-ChamadasGit $sbx).Count -eq 0)
    }
    Check 'desligado: avisa e ensina a ligar' ($r.Saida -match 'desligadas neste PC' -and $r.Saida -match 'memoria\.cmd ligar')
    Check 'desligado: nao copia nada pro capybara-memory' (-not (Test-Path (Join-Path $sbx.Mem 'backups')))
    Check 'desligado: registra no log' (@(Get-SyncLog $sbx | Where-Object { $_ -match 'nao rodou' }).Count -eq 3)
    $r = Invoke-SyncSandbox $sbx -Script 'install-hook.ps1'
    Check 'desligado: install-hook nao reinstala o envio' ($r.Ec -eq 0 -and (Get-Content $settings -Raw) -notmatch 'sync\.cmd')
    $r = Invoke-SyncSandbox $sbx -Script 'snapshot.ps1'
    Check 'desligado: snapshot nao cria tag' ($r.Ec -eq 0 -and -not (Invoke-GitSbx $sbx.Mem tag))

    $bk = Join-Path $sbx.Mem 'backups\global'
    New-Item -ItemType Directory -Force -Path $bk | Out-Null
    [IO.File]::WriteAllText((Join-Path $bk 'CLAUDE.md'), 'do backup')
    [IO.File]::WriteAllText($claudeMd, 'deste PC')
    $r = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Check "desligado: setup nao troca o CLAUDE.md deste PC (ec $($r.Ec))" ($r.Ec -eq 0 -and [IO.File]::ReadAllText($claudeMd) -eq 'deste PC')

    $velha = Join-Path $sbx.Mem 'backups\projects\fake-proj'
    New-Item -ItemType Directory -Force -Path (Join-Path $velha 'memory') | Out-Null
    [IO.File]::WriteAllText((Join-Path $velha 'SOURCE.txt'), 'C:\fake\proj')
    [IO.File]::WriteAllText((Join-Path $velha 'memory\a.md'), 'versao velha')
    $r = Invoke-SyncSandbox $sbx @('fake-proj') -Script 'restore.ps1'
    Check "desligado: restore nao troca a memoria daqui pela velha (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'desligadas neste PC' -and [IO.File]::ReadAllText((Join-Path $sbx.Memoria 'a.md')) -eq "memoria a`n")
    $r = Invoke-SyncSandbox $sbx @('restore') -Script 'chats.ps1'
    Check "desligado: chats restore nao roda (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'desligadas neste PC')

    $acento = Join-Path $sbx.Base "$([char]0xC1)rea de Projetos"
    New-Item -ItemType Directory -Force -Path $acento | Out-Null
    $r = Invoke-SyncSandbox $sbx @($acento, '--root', '--no-sync') -Script 'add-project.ps1'
    $null = Invoke-SyncSandbox $sbx @('desligar') -Script 'memoria.ps1'
    $null = Invoke-SyncSandbox $sbx @('desligar') -Script 'memoria.ps1'
    Check 'pasta com acento sobrevive a cada desligar' (@((Get-Sources $sbx).scan_roots) -contains $acento)

    $antes = [IO.File]::ReadAllText($sources)
    Remove-Item $sources
    $r = Invoke-SyncSandbox $sbx -Script 'memoria.ps1'
    Check 'sources.json sumiu: o PC continua desligado' ($r.Saida -match 'desligadas neste PC')
    [IO.File]::WriteAllText($sources, $antes)

    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check "ligar: sai com 0 (veio $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Check 'ligar: grava sync true' ((Get-Sources $sbx).sync -eq $true)
    Check 'ligar: libera o push' (Test-PushPassa $sbx)
    Check 'ligar: instala o hook deste capybara' ((Get-Content $settings -Raw | ConvertFrom-Json).hooks.SessionEnd[0].hooks[0].command -ceq "cd `"$($sbx.Raiz.Replace('\', '/'))`" && MSYS_NO_PATHCONV=1 cmd.exe /d /c `".\sync.cmd`" --background")
    Check 'ligar: ja envia, sem esperar a sessao fechar' ((Get-CommitsOrigin $sbx) -eq $origin + 1 -and (Get-NoOrigin $sbx 'backups/projects/fake-proj/memory/a.md') -eq 'memoria a')
    Check 'ligar pela primeira vez: restaura o que estava guardado' ([IO.File]::ReadAllText($claudeMd) -eq 'do backup')
    $copias = @(Get-ChildItem (Join-Path $sbx.Home '.claude\capybara-antes') -Recurse -File -Filter 'CLAUDE.md' -ErrorAction SilentlyContinue)
    Check 'ligar pela primeira vez: a versao daqui fica guardada' ($copias.Count -eq 1 -and [IO.File]::ReadAllText($copias[0].FullName) -eq 'deste PC')
    Check 'ligado: nada de memoria no repo capybara' (-not (Test-Path (Join-Path $sbx.Raiz 'backups')))
    $r = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    $encRaiz = ($sbx.Raiz.Substring(0, 1).ToLower() + '-' + ($sbx.Raiz.Substring(2) -creplace '[^A-Za-z0-9]', '-'))
    $consolidada = Join-Path $sbx.Home ".claude\projects\$encRaiz\memory\MEMORY.md"
    Check "ligado: setup restaura as memorias (ec $($r.Ec))" ($r.Ec -eq 0 -and (Test-Path $consolidada))

    Invoke-GitSbx $sbx.Raiz -c user.name=Teste -c user.email=teste@example.invalid commit -q --allow-empty -m codigo | Out-Null
    $r = Invoke-SyncSandbox $sbx -Script 'status.ps1'
    Check "status enxerga o hook (ec $($r.Ec))" ($r.Ec -eq 0 -and $r.Saida -match 'SessionEnd ---\s+Instalado')

    [IO.File]::WriteAllText($settings, '{"hooks":{"SessionEnd":[{"matcher":".*","hooks":[{"type":"command","command":"bash \"/c/x/sync.sh\" --background"}]},{"hooks":[{"type":"command","command":"meu.cmd"}]}]}}')
    $null = Invoke-SyncSandbox $sbx @('desligar') -Script 'memoria.ps1'
    Check 'desligar: tira tambem o hook do sync.sh e deixa os outros' ((Get-Content $settings -Raw) -match 'meu\.cmd' -and (Get-Content $settings -Raw) -notmatch 'sync\.sh')
    [IO.File]::WriteAllText($claudeMd, 'mudado com o envio desligado')
    $r = Invoke-SyncSandbox $sbx @('ligar') -Script 'memoria.ps1'
    Check "religar: manda na hora o que mudou, sem restaurar por cima (ec $($r.Ec))" ([IO.File]::ReadAllText($claudeMd) -eq 'mudado com o envio desligado' -and (Get-NoOrigin $sbx 'backups/global/CLAUDE.md') -eq 'mudado com o envio desligado')

    $propria = Join-Path @(Get-ChildItem (Join-Path $sbx.Home '.claude\projects') -Directory -Filter '*-capybara')[0].FullName 'memory'
    foreach ($nome in 'minha.md', 'capybara__fake-proj__a.md', 'capybara__capybara__fake-proj__a.md', 'capybara__fake-proj__sem-original.md') {
        [IO.File]::WriteAllText((Join-Path $propria $nome), "$nome`n")
    }
    foreach ($volta in 1..2) {
        $null = Invoke-SyncSandbox $sbx @('--no-pull')
        $r = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    }
    $nomes = @(Get-ChildItem $propria -File | ForEach-Object { $_.Name })
    Check "setup repetido: nao duplica memoria ($($nomes -join ' '))" (($nomes | Sort-Object) -join ' ' -eq 'capybara__fake-proj__sem-original.md capybara__minha.md fake-proj__a.md MEMORY.md minha.md')
    $naCopia = @(Invoke-GitSbx $sbx.Origin ls-tree -r --name-only main -- backups/projects/capybara/memory) -join ' '
    Check "sync: a copia consolidada nao volta pro GitHub ($naCopia)" ($naCopia -match 'memory/minha\.md' -and $naCopia -notmatch '__')
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-memoria'
