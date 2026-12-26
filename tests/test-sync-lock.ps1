# test-sync-lock.ps1 - trava do sync.ps1: um sync por vez, trava velha ou abandonada nao prende, pedidos juntos viram nova passada
# Roda via tests\run-all.cmd. SYNC_PS1=<caminho> testa outra copia do sync.ps1.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$passed = 0
$failed = 0
$failures = @()

function Check($nome, $ok) {
    if ($ok) { $script:passed++ } else { $script:failed++; $script:failures += "FAIL: $nome" }
}

function Get-PidMorto {
    $p = Start-Process powershell.exe -ArgumentList '-NoProfile', '-Command', 'exit 0' -WindowStyle Hidden -PassThru
    $p.WaitForExit()
    return $p.Id
}

$sbx = $null
$trava = $null
try {
    $sbx = New-SyncSandbox
    $nome = Get-NomeTrava $sbx
    $pendente = Join-Path $sbx.Logs 'sync.pending'
    $info = Join-Path $sbx.Logs 'sync.lock'
    $epoch = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    New-Item -ItemType Directory -Force -Path $sbx.Logs | Out-Null

    $trava = [System.Threading.Mutex]::new($false, $nome)
    $null = $trava.WaitOne(0)
    [IO.File]::WriteAllText($info, "$PID $epoch")
    $r = Invoke-SyncSandbox $sbx -ComShim
    Check "ocupado: sai com 0 (veio $($r.Ec))" ($r.Ec -eq 0)
    Check "ocupado: avisa que outro sync esta rodando" ($r.Saida -match 'Outro sync em andamento')
    Check "ocupado: nao chama git ($(@(Get-ChamadasGit $sbx).Count) chamada(s))" (@(Get-ChamadasGit $sbx).Count -eq 0)
    Check "ocupado: nao copia nada pro backups/" (-not (Test-Path (Join-Path $sbx.Mem 'backups')))
    Check "ocupado: marca nova passada em logs/sync.pending" (Test-Path $pendente)
    Check "ocupado: registra no log" (@(Get-SyncLog $sbx | Where-Object { $_ -match 'ocupado' }).Count -eq 1)
    Check "ocupado: nao espera a trava ($($r.Ms) ms)" ($r.Ms -lt 45000)

    [IO.File]::WriteAllText($info, "$(Get-PidMorto) $($epoch - 7200)")
    Reset-ShimSandbox $sbx
    $r = Invoke-SyncSandbox $sbx -ComShim
    Check "pid morto no arquivo com a trava viva: continua ocupado" (($r.Ec -eq 0) -and ($r.Saida -match 'Outro sync em andamento') -and (@(Get-ChamadasGit $sbx).Count -eq 0))

    [IO.File]::WriteAllText($info, "$PID $($epoch - 7200)")
    Reset-ShimSandbox $sbx
    $r = Invoke-SyncSandbox $sbx -ComShim
    Check "trava velha (dono vivo ha 2 h): segue sem trava (ec $($r.Ec))" ($r.Ec -eq 0)
    Check "trava velha: avisa no log" (@(Get-SyncLog $sbx | Where-Object { $_ -match 'trava velha' }).Count -eq 1)
    Check "trava velha: faz a passada (copia e commita)" ((Test-Path (Join-Path $sbx.Mem 'backups')) -and (@(Get-ChildItem (Join-Path $sbx.Mem 'backups') -Recurse -Filter 'a.md').Count -eq 1))
    $trava.ReleaseMutex()
    $trava.Dispose()
    $trava = $null

    $alca = [System.Threading.Mutex]::new($false, $nome)
    $helper = Start-Process powershell.exe -ArgumentList '-NoProfile', '-Command', "`$m = [System.Threading.Mutex]::new(`$false, '$nome'); `$null = `$m.WaitOne(0); exit 0" -WindowStyle Hidden -PassThru
    $helper.WaitForExit()
    Reset-ShimSandbox $sbx
    $r = Invoke-SyncSandbox $sbx -ComShim
    Check "trava abandonada (dono morreu): assume e roda (ec $($r.Ec))" (($r.Ec -eq 0) -and (@(Get-ChamadasGit $sbx).Count -gt 0))
    Check "trava abandonada: registra no log" (@(Get-SyncLog $sbx | Where-Object { $_ -match 'abandonada' }).Count -eq 1)
    $alca.Dispose()
    Check "fim normal: apaga logs/sync.lock" (-not (Test-Path $info))
    $livre = [System.Threading.Mutex]::new($false, $nome)
    Check "fim normal: solta a trava" ($livre.WaitOne(0))
    $livre.ReleaseMutex()
    $livre.Dispose()

    Reset-ShimSandbox $sbx
    $noopAntes = @(Get-SyncLog $sbx | Where-Object { $_ -match '\] no-op$' }).Count
    $env:SBX_PENDENTE = $pendente
    try { $r = Invoke-SyncSandbox $sbx -ComShim } finally { Remove-Item env:SBX_PENDENTE }
    $noop = @(Get-SyncLog $sbx | Where-Object { $_ -match '\] no-op$' }).Count - $noopAntes
    Check "pedido durante a passada: faz mais uma passada (passadas sem mudanca: $noop)" ($noop -eq 2)
    Check "pedido durante a passada: consome o logs/sync.pending" (-not (Test-Path $pendente))

    $lockIndex = Join-Path $sbx.Mem '.git\index.lock'
    $lockProx = Join-Path $sbx.Mem '.git\next-index-999.lock'
    foreach ($f in $lockIndex, $lockProx) { [IO.File]::WriteAllText($f, ''); (Get-Item $f).LastWriteTime = (Get-Date).AddHours(-2) }
    [IO.File]::WriteAllText((Join-Path $sbx.Memoria 'b.md'), "memoria b`n")
    $r = Invoke-SyncSandbox $sbx
    Check "lock de git que morreu ha 2 h: apaga index.lock e next-index (ec $($r.Ec))" (-not (Test-Path $lockIndex) -and -not (Test-Path $lockProx))
    Check "lock velho: registra no log" (@(Get-SyncLog $sbx | Where-Object { $_ -match 'lock velho' }).Count -eq 2)
    Check "lock velho: o commit sai" ((Invoke-GitSbx $sbx.Mem ls-files -- backups) -match 'b\.md')

    [IO.File]::WriteAllText($lockIndex, '')
    [IO.File]::WriteAllText((Join-Path $sbx.Memoria 'c.md'), "memoria c`n")
    $r = Invoke-SyncSandbox $sbx
    Check "index.lock recente fica (pode ser de um git vivo)" (Test-Path $lockIndex)
    Remove-Item $lockIndex -Force

    $commitsAntes = [int](Invoke-GitSbx $sbx.Mem rev-list --count HEAD)
    [IO.File]::WriteAllText((Join-Path $sbx.Memoria 'd.md'), "memoria d`n")
    $r = Invoke-SyncSandbox $sbx @('--background')
    $jaCommitou = [bool]((Invoke-GitSbx $sbx.Mem ls-files -- backups) -match 'd\.md')
    $limite = (Get-Date).AddSeconds(90)
    while ([int](Invoke-GitSbx $sbx.Mem rev-list --count HEAD) -eq $commitsAntes -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 500 }
    while ((Test-Path $info) -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 200 }
    Check "--background: volta antes de o sync terminar (ec $($r.Ec), $($r.Ms) ms)" ($r.Ec -eq 0 -and -not $jaCommitou)
    Check "--background: o sync roda solto e commita" ((Invoke-GitSbx $sbx.Mem ls-files -- backups) -match 'd\.md')
    Check "--background: o log marca [BG]" (@(Get-SyncLog $sbx | Where-Object { $_ -match '\[BG\]' }).Count -gt 0)

    Remove-Item (Join-Path $sbx.Logs 'sync.log') -Force
    $r = Invoke-SyncSandbox $sbx @('--dry-run')
    Check "dry-run nao usa a trava nem o log" (($r.Ec -eq 0) -and (@(Get-SyncLog $sbx).Count -eq 0))
} finally {
    if ($trava) { try { $trava.ReleaseMutex() } catch { }; $trava.Dispose() }
    Remove-SyncSandbox $sbx
}

Write-Host ""
Write-Host "==== test-sync-lock ====" -ForegroundColor Cyan
Write-Host "passed: $passed" -ForegroundColor Green
Write-Host "failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
