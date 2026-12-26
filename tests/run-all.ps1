# run-all.ps1 - Roda todos os testes de tests/
$ErrorActionPreference = 'Continue'

$testsDir = $PSScriptRoot
$tests = @(
    'test-sintaxe.ps1',
    'test-encoding.ps1',
    'test-sync-dry-run.ps1',
    'test-skills.ps1',
    'test-hooks.ps1',
    'test-gitignore-policy.ps1',
    'test-command-discovery.ps1',
    'test-permissions.ps1',
    'test-doctor.ps1',
    'test-pre-commit.ps1',
    'test-project-name.ps1',
    'test-sync-dir.ps1',
    'test-sync-lock.ps1',
    'test-sync-conflito.ps1',
    'test-sync-dois-pcs.ps1',
    'test-dois-pcs-conteudo.ps1',
    'test-nomes-iguais.ps1',
    'test-memoria.ps1',
    'test-memoria-pc-novo.ps1',
    'test-update.ps1',
    'test-instalador.ps1'
)

$total = 0
$failed = 0
foreach ($t in $tests) {
    $path = Join-Path $testsDir $t
    if (-not (Test-Path $path)) {
        Write-Host "(skip $t - nao existe)" -ForegroundColor Yellow
        continue
    }
    Write-Host ""
    Write-Host ">>> Rodando $t" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $path
    $total++
    if ($LASTEXITCODE -ne 0) { $failed++ }
}

Write-Host ""
Write-Host "==== TOTAL ====" -ForegroundColor Cyan
Write-Host "Suites rodados: $total"
Write-Host "Suites com falha: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
exit $failed
