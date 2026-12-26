# test-update.ps1 - update.cmd --so-baixar: baixa a versao nova sem perder nem travar o que a pessoa mudou na pasta
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$base = Join-Path ([IO.Path]::GetTempPath()) ('capybara-upd-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$origem = Join-Path $base 'origem'
$pasta = Join-Path $base 'pasta do capybara'

function Write-Origem([string]$arquivo, [string]$texto, [string]$titulo) {
    [IO.File]::WriteAllText((Join-Path $origem $arquivo), $texto)
    Invoke-GitSbx $origem add -- . | Out-Null
    Invoke-GitSbx $origem commit -q -m $titulo | Out-Null
}

function Invoke-Update([string[]]$argumentos = @('--so-baixar')) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $saida = & cmd.exe /c "$pasta\update.cmd" @argumentos 2>&1; $ec = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    return @{ Ec = $ec; Saida = (@($saida) | ForEach-Object { "$_" }) -join "`n" }
}

function Read-Pasta([string]$arquivo) { return [IO.File]::ReadAllText((Join-Path $pasta $arquivo)).Replace("`r`n", "`n") }
function Test-Parado { return (Test-Path "$pasta\.git\rebase-merge") -or (Test-Path "$pasta\.git\rebase-apply") }

$antes = @{ GIT_CONFIG_GLOBAL = $env:GIT_CONFIG_GLOBAL; USERPROFILE = $env:USERPROFILE }
try {
    New-Item -ItemType Directory -Force -Path $origem, (Join-Path $base 'casa') | Out-Null
    $env:GIT_CONFIG_GLOBAL = Join-Path $base 'gitconfig'
    $env:USERPROFILE = Join-Path $base 'casa'
    [IO.File]::WriteAllText($env:GIT_CONFIG_GLOBAL, "[user]`n`tname = Teste`n`temail = teste@example.invalid`n[init]`n`tdefaultBranch = main`n")
    foreach ($f in 'update.cmd', 'update.ps1', 'lib-paths.ps1', '.gitattributes') { Copy-Item (Join-Path $script:repoReal $f) $origem }
    Invoke-GitSbx $origem init -q | Out-Null
    Write-Origem 'nota.md' "linha 1`nlinha 2`n" 'primeira'
    Invoke-GitSbx $base clone -q $origem $pasta | Out-Null

    $r = Invoke-Update
    Check "nada novo: diz isso (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'ja esta na versao mais nova')

    [IO.File]::WriteAllText("$pasta\minha.md", 'arquivo meu')
    [IO.File]::WriteAllText("$pasta\update.ps1", ([IO.File]::ReadAllText("$pasta\update.ps1") + "# ajuste meu`n"))
    Write-Origem 'nota.md' "linha 1 nova`nlinha 2`n" 'feat: (nota) linha nova'
    $r = Invoke-Update
    Check "mudanca sem commit na pasta: baixa mesmo assim (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'feat: \(nota\) linha nova' -and (Read-Pasta 'nota.md') -match 'linha 1 nova')
    Check 'e o que a pessoa mudou continua la' ((Read-Pasta 'update.ps1') -match '# ajuste meu' -and (Read-Pasta 'minha.md') -eq 'arquivo meu')
    Invoke-GitSbx $pasta checkout -q -- update.ps1 | Out-Null

    [IO.File]::WriteAllText("$pasta\nota.md", "linha 1 minha`nlinha 2`n")
    Write-Origem 'nota.md' "linha 1 deles`nlinha 2`n" 'fix: (nota) mesma linha'
    $r = Invoke-Update
    Check "mesma linha, sem commit: fica com a nova, sem marca de conflito (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and (Read-Pasta 'nota.md') -eq "linha 1 deles`nlinha 2`n" -and -not (Invoke-GitSbx $pasta ls-files --unmerged))
    Check 'e a minha fica guardada, com o caminho para ver' ("$(Invoke-GitSbx $pasta stash show -p)" -match 'linha 1 minha' -and $r.Saida -match 'git stash show -p')

    [IO.File]::WriteAllText("$pasta\nota.md", "linha 1 do meu commit`nlinha 2`n")
    Invoke-GitSbx $pasta commit -q -m 'meu commit' -- nota.md | Out-Null
    $meu = "$(Invoke-GitSbx $pasta rev-parse HEAD)"
    [IO.File]::WriteAllText("$pasta\update.ps1", ([IO.File]::ReadAllText("$pasta\update.ps1") + "# outro ajuste`n"))
    Write-Origem 'nota.md' "linha 1 deles 2`nlinha 2`n" 'fix: (nota) mesma linha outra vez'
    $r = Invoke-Update
    Check "commit meu na mesma linha: desiste e deixa tudo como estava (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and -not (Test-Parado) -and "$(Invoke-GitSbx $pasta rev-parse HEAD)" -eq $meu -and (Read-Pasta 'nota.md') -match 'do meu commit' -and (Read-Pasta 'update.ps1') -match '# outro ajuste')
    Check 'e diz o que fazer' ($r.Saida -match 'git pull --rebase origin main')

    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $script:gitReal -C $pasta stash -q 2>&1 | Out-Null
    & $script:gitReal -C $pasta pull --rebase origin main 2>&1 | Out-Null
    $ErrorActionPreference = $prev
    $r = Invoke-Update
    Check "rebase ja parado pela pessoa: nao mexe nele (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and (Test-Parado) -and $r.Saida -match 'rebase parado')
    Invoke-GitSbx $pasta rebase --abort | Out-Null

    $r = Invoke-Update @('--so-baixar', '--force-clean')
    Check "--force-clean nao joga fora commit, so mudanca solta (ec $($r.Ec))" ($r.Ec -eq 1 -and "$(Invoke-GitSbx $pasta rev-parse HEAD)" -eq $meu -and -not (Test-Path "$pasta\minha.md"))
    Invoke-GitSbx $pasta reset -q --hard origin/main | Out-Null

    $cmd = [IO.File]::ReadAllText("$origem\update.cmd").TrimEnd()
    Write-Origem 'update.cmd' "@echo off`r`nrem linha nova`r`n$($cmd.Substring($cmd.IndexOf("`n") + 1))`r`necho NAO DEVIA RODAR`r`necho NAO DEVIA RODAR`r`n" 'fix: (update) muda o proprio update.cmd'
    $r = Invoke-Update
    Check "o update.cmd troca a si mesmo sem rodar pedaco do novo (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'muda o proprio' -and $r.Saida -notmatch 'NAO DEVIA|reconhecid|recognized')

    Invoke-GitSbx $pasta remote set-url origin (Join-Path $base 'nao-existe') | Out-Null
    $r = Invoke-Update
    Check "sem conseguir baixar: diz o motivo e sai com erro (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match 'Nao deu para baixar a versao nova' -and $r.Saida -match 'nao-existe')
    $r = Invoke-Update @()
    Check "update inteiro sem conseguir baixar: para no primeiro passo (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match '1/4' -and $r.Saida -notmatch '2/4')

    Remove-Item "$pasta\.git" -Recurse -Force
    $r = Invoke-Update
    Check "pasta baixada como ZIP: explica (ec $($r.Ec))" ($r.Ec -eq 1 -and $r.Saida -match 'nao veio de um git clone')
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    foreach ($k in $antes.Keys) { Set-Item "env:$k" $antes[$k] }
    if (Test-Path $base) { cmd /c rmdir /s /q "$base" 2>$null }
}

Exit-Suite 'test-update'
