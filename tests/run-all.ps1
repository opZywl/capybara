# run-all.ps1 - Roda todos os testes de tests/
#
#   -Parte 2/4   roda so a segunda de quatro partes (e assim que o GitHub divide o trabalho)
param([ValidatePattern('^([1-9]\d*/[1-9]\d*)?$')][string]$Parte = '')

$ErrorActionPreference = 'Continue'
if ($env:CAPYBARA_PAINEL) { try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {} }

$testes = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter 'test-*.ps1' | Sort-Object { $_.Name -ne 'test-sintaxe.ps1' }, Name)
if ($Parte) {
    $qual, $de = $Parte -split '/' | ForEach-Object { [int]$_ }
    $testes = @(for ($i = $qual - 1; $i -lt $testes.Count; $i += $de) { $testes[$i] })
}

$falhas = @()
foreach ($teste in $testes) {
    Write-Host ""
    Write-Host ">>> Rodando $($teste.Name)" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $teste.FullName
    if ($LASTEXITCODE -ne 0) { $falhas += $teste.Name }
}

Write-Host ""
Write-Host "==== TOTAL ====" -ForegroundColor Cyan
Write-Host "Suites rodadas: $($testes.Count)"
Write-Host "Suites com falha: $($falhas.Count) $($falhas -join ', ')" -ForegroundColor $(if ($falhas.Count -eq 0) { 'Green' } else { 'Red' })
exit $falhas.Count
