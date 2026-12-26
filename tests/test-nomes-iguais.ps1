# test-nomes-iguais.ps1 - projetos com o mesmo nome de pasta, projeto que mudou de lugar e add-project --nome
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')
. (Join-Path $script:repoReal 'lib-paths.ps1')

function Get-Viva($pc, [string]$pasta) { return (Join-Path $pc.Home ".claude\projects\$(Get-EncodedName $pasta)\memory") }

function Write-Memoria($pc, [string]$pasta, [string]$nome, [string]$texto) {
    New-Item -ItemType Directory -Force -Path $pasta, (Get-Viva $pc $pasta) | Out-Null
    [IO.File]::WriteAllText((Join-Path (Get-Viva $pc $pasta) $nome), "$texto`n")
}

function Read-Memoria($pc, [string]$pasta, [string]$nome) {
    $f = Join-Path (Get-Viva $pc $pasta) $nome
    if (Test-Path $f) { return [IO.File]::ReadAllText($f).Trim() }
    return ''
}

function Get-Copias { return (@(Invoke-GitSbx $sbx.Origin ls-tree --name-only main backups/projects/) -replace '^backups/projects/', '' | Sort-Object) -join ' ' }
function Get-NaCopia([string]$arquivo) { return (Get-NoOrigin $sbx "backups/projects/$arquivo").Trim() }

$sbx = $null
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'setup.ps1', 'add-project.ps1'
    cmd /c rmdir /s /q "$(Join-Path $sbx.Home '.claude\projects\c--fake-proj')"
    $a = Join-Path $sbx.Base 'proj\clienteA\frontend'
    $b = Join-Path $sbx.Base 'proj\clienteB\frontend'
    $solta = Join-Path $sbx.Base 'proj\frontend'
    foreach ($p in @($a, $b)) {
        $dono = Split-Path (Split-Path $p -Parent) -Leaf
        Write-Memoria $sbx $p 'MEMORY.md' "indice do $dono"
        Write-Memoria $sbx $p "$dono.md" "nota do $dono"
        New-Item -ItemType Directory -Force -Path "$p\.claude\agents" | Out-Null
        [IO.File]::WriteAllText("$p\.claude\agents\a.md", "agente do $dono`n")
    }
    $r = Invoke-SyncSandbox $sbx
    Check "dois projetos com o mesmo nome de pasta: uma copia para cada um (ec $($r.Ec): $(Get-Copias))" ($r.Ec -eq 0 -and (Get-Copias) -eq 'clienteA-frontend clienteB-frontend')
    Check 'cada copia so tem o que e do projeto dela' ((Get-NaCopia 'clienteA-frontend/memory/MEMORY.md') -eq 'indice do clienteA' -and (Get-NaCopia 'clienteB-frontend/memory/MEMORY.md') -eq 'indice do clienteB' -and -not (Get-NaCopia 'clienteA-frontend/memory/clienteB.md') -and (Get-NaCopia 'clienteB-frontend/agents/a.md') -eq 'agente do clienteB')
    $r = Invoke-SyncSandbox $sbx
    Check "nada mudou: nada para enviar ($($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'Nada novo')

    Write-Memoria $sbx $solta 'MEMORY.md' 'indice da solta'
    $r = Invoke-SyncSandbox $sbx
    Check "o que fica direto na pasta de projetos usa o proprio nome ($(Get-Copias))" ((Get-NaCopia 'frontend/memory/MEMORY.md') -eq 'indice da solta')

    $pc2 = $sbx.Clone()
    $pc2.Raiz = Join-Path $sbx.Base 'pc2\capybara'
    $pc2.Mem = Join-Path $sbx.Base 'pc2\capybara-memory'
    $pc2.Home = Join-Path $sbx.Base 'pc2\home'
    $pc2.Logs = Join-Path $pc2.Raiz 'logs'
    $dev = Join-Path $sbx.Base 'pc2\dev'
    $a2 = Join-Path $dev 'clienteA\frontend'
    $b2 = Join-Path $dev 'clienteB\frontend'
    $c2 = Join-Path $dev 'clienteC\frontend'
    New-Item -ItemType Directory -Force -Path $pc2.Raiz, (Join-Path $pc2.Home '.claude'), $a2, $b2 | Out-Null
    Copy-Item (Join-Path $sbx.Raiz '*') $pc2.Raiz -Recurse -Exclude logs, sources.json
    [IO.File]::WriteAllText((Join-Path $pc2.Raiz 'sources.json'), (@{ scan_roots = @($dev); extra_projects = @{} } | ConvertTo-Json))
    Invoke-GitSbx $sbx.Base clone -q $sbx.Origin $pc2.Mem | Out-Null
    Rename-Item (Join-Path $sbx.Base 'proj') 'proj-do-pc1'
    $r = Invoke-SyncSandbox $pc2 -Script 'setup.ps1'
    Check "outro PC, em outra pasta: cada projeto recebe a memoria certa (ec $($r.Ec): A=$(Read-Memoria $pc2 $a2 'MEMORY.md'), B=$(Read-Memoria $pc2 $b2 'MEMORY.md'))" ((Read-Memoria $pc2 $a2 'MEMORY.md') -eq 'indice do clienteA' -and (Read-Memoria $pc2 $b2 'MEMORY.md') -eq 'indice do clienteB' -and -not (Read-Memoria $pc2 $a2 'clienteB.md'))
    Check 'outro PC: os agentes tambem' ([IO.File]::ReadAllText("$b2\.claude\agents\a.md").Trim() -eq 'agente do clienteB')
    Write-Memoria $pc2 $c2 'MEMORY.md' 'indice do clienteC'
    Write-Memoria $pc2 $b2 'clienteB.md' 'nota do clienteB, mudada no PC 2'
    $r = Invoke-SyncSandbox $pc2
    Check "outro PC envia: usa as mesmas copias e nao toma a de um projeto que so existe no primeiro ($(Get-Copias))" ((Get-Copias) -eq 'clienteA-frontend clienteB-frontend clienteC-frontend frontend' -and (Get-NaCopia 'frontend/memory/MEMORY.md') -eq 'indice da solta' -and (Get-NaCopia 'clienteB-frontend/memory/clienteB.md') -match 'PC 2')
    Check 'avisa como juntar, se for o mesmo projeto' ($r.Saida -match 'A copia frontend e de uma pasta que nao esta neste PC.*--nome frontend')
    $r = Invoke-SyncSandbox $pc2 @('--check-only')
    Check "outro PC: depois de enviar fica em dia (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    Rename-Item (Join-Path $sbx.Base 'proj-do-pc1') 'proj'
    Rename-Item $dev 'dev-do-pc2'
    $r = Invoke-SyncSandbox $sbx
    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "de volta ao primeiro PC: a pasta do outro nao vira mudanca (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and "$(Invoke-GitSbx $sbx.Origin rev-list --count main '--' backups/projects/clienteA-frontend/SOURCE.txt)" -eq '1')

    $velha = Join-Path $sbx.Base 'proj\loja'
    $nova = Join-Path $sbx.Base 'outros\loja'
    Write-Memoria $sbx $velha 'nota.md' 'nota da loja'
    $null = Invoke-SyncSandbox $sbx
    New-Item -ItemType Directory -Force -Path (Split-Path $nova -Parent) | Out-Null
    Move-Item $velha $nova
    Write-Memoria $sbx $nova 'nova.md' 'escrita depois da mudanca'
    $r = Invoke-SyncSandbox $sbx
    Check "pasta mudou de lugar: continua na mesma copia ($(Get-Copias))" ((Get-Copias) -match '(^| )loja( |$)' -and (Get-NaCopia 'loja/SOURCE.txt') -eq $nova -and (Get-NaCopia 'loja/memory/nova.md') -and (Get-NaCopia 'loja/memory/nota.md'))
    $r = Invoke-SyncSandbox $sbx
    Check "pasta mudou de lugar: o envio seguinte nao repete nada ($($r.Saida))" ($r.Saida -match 'Nada novo')
    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "pasta mudou de lugar: --check-only fica em dia (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
    $r = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Check "pasta mudou de lugar: setup traz a memoria antiga para o lugar novo (ec $($r.Ec))" ((Read-Memoria $sbx $nova 'nota.md') -eq 'nota da loja')
    Write-Memoria $sbx $nova 'nota.md' 'nota da loja, versao 2'
    $null = Invoke-SyncSandbox $sbx
    $r = Invoke-SyncSandbox $sbx
    Check "a pasta antiga, com a versao velha, nao vira aviso para sempre ($($r.Saida))" ($r.Saida -notmatch 'mudaram em outro PC' -and (Get-NaCopia 'loja/memory/nota.md') -match 'versao 2')

    $funda = Join-Path $sbx.Base 'proj\clientes\loja'
    New-Item -ItemType Directory -Force -Path (Split-Path $funda -Parent) | Out-Null
    Move-Item $nova $funda
    Write-Memoria $sbx $funda 'funda.md' 'escrita na subpasta'
    $r = Invoke-SyncSandbox $sbx
    Check "foi para uma subpasta: copia nova, e avisa como juntar ($(Get-Copias): $($r.Saida))" ((Get-NaCopia 'clientes-loja/memory/funda.md') -and -not (Get-NaCopia 'loja/memory/funda.md') -and $r.Saida -match '--nome loja')
    $r = Invoke-SyncSandbox $sbx @($funda, '--nome', 'loja') -Script 'add-project.ps1'
    Check "add-project --nome junta com a copia antiga (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-Sources $sbx).extra_projects.loja -eq $funda -and (Get-NaCopia 'loja/memory/funda.md'))
    $null = Invoke-SyncSandbox $sbx -Script 'setup.ps1'
    Check 'e a memoria de antes chega na subpasta' ((Read-Memoria $sbx $funda 'nota.md') -match 'versao 2')
    $r = Invoke-SyncSandbox $sbx
    Check "depois de juntar, sem vai e volta ($($r.Saida))" ($r.Saida -match 'Nada novo' -and $r.Saida -notmatch 'mudaram em outro PC')

    $antes = [IO.File]::ReadAllText((Join-Path $sbx.Raiz 'sources.json'))
    $r = Invoke-SyncSandbox $sbx @($b, '--nome', 'clienteA-frontend', '--no-sync') -Script 'add-project.ps1'
    Check "add-project --nome com o nome de outro projeto daqui: recusa (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match 'ja e o nome de' -and [IO.File]::ReadAllText((Join-Path $sbx.Raiz 'sources.json')) -eq $antes)
    $r = Invoke-SyncSandbox $sbx @($b, '--no-sync') -Script 'add-project.ps1'
    Check "add-project sem --nome: guarda com o nome da copia dele (ec $($r.Ec))" ($r.Ec -eq 0 -and (Get-Sources $sbx).extra_projects.'clienteB-frontend' -eq $b)
    $r = Invoke-SyncSandbox $sbx @($b, '--nome') -Script 'add-project.ps1'
    Check "add-project --nome sem o nome: mostra o uso (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'Uso:')

    $raizDisco = Join-Path $sbx.Home '.claude\projects\c--\memory'
    $clone = Join-Path $sbx.Home '.claude\projects\c--capybara-antigo-que-sumiu\memory'
    New-Item -ItemType Directory -Force -Path $raizDisco, $clone | Out-Null
    [IO.File]::WriteAllText("$raizDisco\nota.md", "nota da raiz`n")
    [IO.File]::WriteAllText("$clone\MEMORY.md", "# Memoria consolidada - espelho`n")
    [IO.File]::WriteAllText("$clone\loja__nota.md", "copia da nota`n")
    [IO.File]::WriteAllText("$clone\propria.md", "nota propria`n")
    $r = Invoke-SyncSandbox $sbx
    Check "Claude aberto na raiz do disco: envia sem quebrar (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Get-NaCopia 'C/memory/nota.md') -eq 'nota da raiz')
    Check "pasta de um capybara que sumiu: so vai o que e dele ($(Get-Copias))" ((Get-NaCopia 'capybara-antigo-que-sumiu/memory/propria.md') -and -not (Get-NaCopia 'capybara-antigo-que-sumiu/memory/loja__nota.md') -and -not (Get-NaCopia 'capybara-antigo-que-sumiu/memory/MEMORY.md'))
    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "raiz do disco: depois de enviar fica em dia (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0)
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    Remove-SyncSandbox $sbx
}

Exit-Suite 'test-nomes-iguais'
