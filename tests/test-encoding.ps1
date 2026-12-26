# test-encoding.ps1 - Testes do encoder/decoder em lib-paths.ps1
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'

$testsDir = $PSScriptRoot
$repoRoot = Split-Path -Parent $testsDir
. "$repoRoot\lib-paths.ps1"

$passed = 0
$failed = 0
$failures = @()

function Assert-Eq($actual, $expected, $name) {
    if ($actual -eq $expected) {
        $script:passed++
    } else {
        $script:failed++
        $script:failures += "FAIL: $name`n  expected: $expected`n  got:      $actual"
    }
}

foreach ($d in @('2026-12-31', '2026-W53'), @('2027-01-01', '2026-W53'), @('2027-01-03', '2026-W53'), @('2027-01-04', '2027-W01'), @('2024-12-29', '2024-W52'), @('2024-12-30', '2025-W01'), @('2026-01-01', '2026-W01')) {
    Assert-Eq (Get-SemanaIso ([datetime]$d[0])) $d[1] "semana ISO de $($d[0])"
}

# 1. Encoding basico (Windows)
Assert-Eq (Get-EncodedName "C:\Users\ana\projetos\capybara") `
    "c--Users-ana-projetos-capybara" `
    "encode capybara simples"

# 2. Encoding com dot
Assert-Eq (Get-EncodedName "C:\Users\ana\projetos\site.web") `
    "c--Users-ana-projetos-site-web" `
    "encode com dot"

# 3. Encoding com underscore
Assert-Eq (Get-EncodedName "C:\Users\ana\projetos\minha_api") `
    "c--Users-ana-projetos-minha-api" `
    "encode com underscore"

# 4. Encoding com dash preserva dash
Assert-Eq (Get-EncodedName "C:\Users\ana\projetos\Lista-Compras") `
    "c--Users-ana-projetos-Lista-Compras" `
    "encode com dash preserva"

# 5. Encoding caminho diferente de drive
Assert-Eq (Get-EncodedName "D:\dev\projeto-novo") `
    "d--dev-projeto-novo" `
    "encode drive D"

# 6. Encoding lowercase drive
Assert-Eq (Get-EncodedName "c:\test") `
    "c--test" `
    "encode drive lowercase ja"

Assert-Eq (Get-EncodedName "C:\Users\ana\Meus Projetos\a (novo)") `
    "c--Users-ana-Meus-Projetos-a--novo-" `
    "encode com espaco e parenteses"
Assert-Eq (Get-EncodedName ("C:\a" + [char]0xE7 + [char]0xE3 + "o")) `
    "c--a--o" `
    "encode com acento"

$base = Join-Path ([IO.Path]::GetFullPath([IO.Path]::GetTempPath())) ("capybara-encoding-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    foreach ($nome in @('minha_api', 'site.web', 'Lista-Compras', 'Meu Projeto', ('Caf' + [char]0xE9), 'a - b', '.oculta', 'site', 'site\web-antigo')) {
        $pasta = Join-Path $base $nome
        New-Item -ItemType Directory -Force -Path $pasta | Out-Null
        Assert-Eq (Resolve-EncodedPath (Get-EncodedName $pasta)) (Get-Item -LiteralPath $pasta -Force).FullName "decode $nome"
    }
    Assert-Eq (Resolve-EncodedPath ((Get-EncodedName $base) + '-nao-existe')) $null "decode de pasta que nao existe"
} finally {
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

# 10. Get-FrontmatterField
$sampleMem = [IO.Path]::GetTempFileName()
[IO.File]::WriteAllText($sampleMem, "---`nname: exemplo`ndescription: descricao de teste`n---`ncorpo`n")
Assert-Eq (Get-FrontmatterField -filePath $sampleMem -field 'description') "descricao de teste" "description do frontmatter"
Remove-Item $sampleMem -Force

# 11. Read-SourcesConfig sempre retorna estrutura valida
$cfg = Read-SourcesConfig $repoRoot
if ($cfg -and $cfg.scan_roots -and ($cfg.scan_roots.Count -ge 0)) {
    $script:passed++
} else {
    $script:failed++
    $script:failures += "FAIL: Read-SourcesConfig retornou estrutura invalida"
}

Write-Host ""
Write-Host "==== test-encoding ====" -ForegroundColor Cyan
Write-Host "passed: $passed" -ForegroundColor Green
Write-Host "failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failures.Count -gt 0) {
    Write-Host ""
    $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
