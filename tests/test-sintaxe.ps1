# test-sintaxe.ps1 - Todo .ps1 do repo abre no Windows PowerShell 5.1
# Sem BOM ele le o arquivo como ANSI: um travessao dentro de aspas duplas fecha a string e quebra o script.
# Dois travessoes se anulam e o arquivo abre, mas o codigo entre eles vira texto: por isso compara com a leitura em UTF-8.

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$scripts = @(Get-ChildItem $repoRoot -File -Filter '*.ps1') + @(Get-ChildItem $PSScriptRoot -File -Filter '*.ps1') + @(Get-ChildItem (Join-Path $repoRoot 'tools') -Recurse -File -Filter '*.ps1')
$falhas = @()

function Get-Comandos($ast) {
    return @($ast.FindAll({ param($no) $no -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.Extent.StartLineNumber })
}

foreach ($s in $scripts) {
    $erros = $null
    $lido = [System.Management.Automation.Language.Parser]::ParseFile($s.FullName, [ref]$null, [ref]$erros)
    if ($erros) { $falhas += "FAIL: $($s.Name):$($erros[0].Extent.StartLineNumber) $($erros[0].Message)"; continue }
    $texto = [System.IO.File]::ReadAllText($s.FullName, [System.Text.Encoding]::UTF8)
    $certo = [System.Management.Automation.Language.Parser]::ParseInput($texto, [ref]$null, [ref]$null)
    $sumiu = @(Compare-Object (Get-Comandos $certo) (Get-Comandos $lido) | Where-Object { $_.SideIndicator -eq '<=' })
    if ($sumiu.Count -gt 0) { $falhas += "FAIL: $($s.Name):$($sumiu[0].InputObject) vira texto no PowerShell 5.1: tire acento, travessao e emoji das aspas" }
}

Write-Host ""
Write-Host "==== test-sintaxe ====" -ForegroundColor Cyan
Write-Host "passed: $($scripts.Count - $falhas.Count)" -ForegroundColor Green
Write-Host "failed: $($falhas.Count)" -ForegroundColor $(if ($falhas.Count -eq 0) { 'Green' } else { 'Red' })
if ($falhas.Count -gt 0) {
    $falhas | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
