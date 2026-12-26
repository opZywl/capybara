# test-sem-parar.ps1 - Pasta sem Git, settings.json vazio e programa que escreve um aviso nao param o script no meio
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$sbx = $null
$pathAntes = $env:PATH
$tetoAntes = $env:GIT_CEILING_DIRECTORIES
try {
    $sbx = New-SyncSandbox
    Copy-Scripts $sbx 'status.ps1', 'doctor.ps1', 'renew.ps1', 'install-hook.ps1', 'sync.cmd'
    $settings = Join-Path $sbx.Home '.claude\settings.json'

    [IO.File]::WriteAllText($settings, '')
    $r = Invoke-SyncSandbox $sbx -Script 'install-hook.ps1'
    $comando = try { (Get-Content $settings -Raw | ConvertFrom-Json).hooks.SessionEnd[0].hooks[0].command } catch { '' }
    Check "install-hook com settings.json vazio (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $comando -match 'sync\.cmd')

    Remove-Item -LiteralPath (Join-Path $sbx.Raiz '.git') -Recurse -Force
    $env:GIT_CEILING_DIRECTORIES = $sbx.Base
    $r = Invoke-SyncSandbox $sbx -Script 'status.ps1'
    Check "status em pasta sem Git vai ate o fim (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match 'nao veio do git clone' -and $r.Saida -match 'Ultimas 5 entradas')
    $r = Invoke-SyncSandbox $sbx -Script 'doctor.ps1'
    Check "doctor em pasta sem Git chega no resumo (ec $($r.Ec): $($r.Saida))" ($r.Saida -match 'nao veio do git clone' -and $r.Saida -match 'Resumo: OK=')

    $conta = '{"activeAccountNumber":1,"accounts":[{"number":1,"email":"a@example.invalid","alias":"zywl","active":true,"usage":{"fiveHour":null}}]}'
    [IO.File]::WriteAllText("$($sbx.Bin)\contas.json", $conta)
    [IO.File]::WriteAllText("$($sbx.Bin)\cswap.cmd", "@echo off`r`necho aviso do cswap 1>&2`r`ntype `"%~dp0contas.json`"`r`n")
    [IO.File]::WriteAllText("$($sbx.Bin)\claude.cmd", "@echo off`r`necho aviso do claude 1>&2`r`necho ok`r`n")
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
    $r = Invoke-SyncSandbox $sbx -Script 'renew.ps1' -ComShim
    Check "renew: aviso no stderr nao e falha (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 0 -and $r.Saida -match '1 conta\(s\) aquecida')
    [IO.File]::WriteAllText("$($sbx.Bin)\claude.cmd", "@echo off`r`necho sem acesso a org 1>&2`r`nexit /b 1`r`n")
    $r = Invoke-SyncSandbox $sbx -Script 'renew.ps1' -ComShim
    Check "renew: conta que falha mostra o motivo que veio do claude (ec $($r.Ec): $($r.Saida))" ($r.Ec -eq 1 -and $r.Saida -match '1 \(zywl\): sem acesso a org')
} catch {
    Check "excecao: $_ $($_.ScriptStackTrace)" $false
} finally {
    $env:PATH = $pathAntes
    $env:GIT_CEILING_DIRECTORIES = $tetoAntes
    Remove-SyncSandbox $sbx
}
Exit-Suite 'test-sem-parar'
