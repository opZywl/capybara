# test-sync-dry-run.ps1 - sync.ps1 --dry-run e --check-only apontam o que mudou sem mexer em nada
# Roda via tests\run-all.cmd. SYNC_PS1=<caminho> testa outra copia do sync.ps1.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sync-sandbox.ps1')

$passed = 0
$failed = 0
$failures = @()

function Check($nome, $ok) {
    if ($ok) { $script:passed++ } else { $script:failed++; $script:failures += "FAIL: $nome" }
}

function Get-Estado($sbx) { return (@(Invoke-GitSbx $sbx.Mem status --porcelain) + @(Invoke-GitSbx $sbx.Mem rev-parse HEAD)) -join "`n" }

$sbx = $null
try {
    $sbx = New-SyncSandbox
    $antes = Get-Estado $sbx

    $r = Invoke-SyncSandbox $sbx @('--dry-run')
    Check "--dry-run: sai com 0 (veio $($r.Ec))" ($r.Ec -eq 0)
    Check '--dry-run: lista a memoria nova' ($r.Saida -match 'Faria' -and $r.Saida -match '/memory \(2 arquivos\)')
    Check '--dry-run: nao mexe no capybara-memory' ((Get-Estado $sbx) -eq $antes)

    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "--check-only: sai com 1 quando falta enviar (veio $($r.Ec))" ($r.Ec -eq 1)
    Check '--check-only: nao mexe no capybara-memory' ((Get-Estado $sbx) -eq $antes)

    $r = Invoke-SyncSandbox $sbx
    Check "sync de verdade: sai com 0 (veio $($r.Ec))" ($r.Ec -eq 0)
    $r = Invoke-SyncSandbox $sbx @('--check-only')
    Check "--check-only: sai com 0 depois do sync (veio $($r.Ec))" ($r.Ec -eq 0)
} finally {
    Remove-SyncSandbox $sbx
}

Write-Host ""
Write-Host "==== test-sync-dry-run ====" -ForegroundColor Cyan
Write-Host "passed: $passed" -ForegroundColor Green
Write-Host "failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
