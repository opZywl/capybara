# test-project-name.ps1 - Get-ProjectName (lib-paths.ps1): mesmo resultado e SOURCE.txt lido uma vez por execucao
# Roda via tests\run-all.cmd

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'lib-paths.ps1')

$passed = 0
$failed = 0
$failures = @()

function Check($nome, $ok) {
    if ($ok) { $script:passed++ } else { $script:failed++; $script:failures += "FAIL: $nome" }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ("capybara-projname-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$fake = Join-Path $base 'repo'
$bp = Join-Path $base 'capybara-memory\backups\projects'
$raiz = Join-Path $base 'projetos'
New-Item -ItemType Directory -Force -Path $bp, $raiz, (Join-Path $raiz 'gamma_proj') | Out-Null

function New-BackupDir($nome, $conteudo) {
    $d = Join-Path $bp $nome
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    if ($null -ne $conteudo) { [IO.File]::WriteAllText((Join-Path $d 'SOURCE.txt'), $conteudo) }
}

try {
    New-BackupDir 'alpha' "C:\Users\fulano\projetos\alpha`r`n"
    New-BackupDir 'beta.core' 'C:\Users\fulano\projetos\beta.core'
    New-BackupDir 'beta-dup' 'C:\Users\fulano\projetos\beta.core'
    New-BackupDir 'sem-source' $null
    New-BackupDir 'admin.core' 'C:\Users\outra\projetos\admin.core'
    New-BackupDir 'core' $null
    New-BackupDir 'Lista-Compras' $null
    New-BackupDir 'dup.x' $null
    New-BackupDir 'dup_x' $null
    $roots = @($raiz)
    $encRaiz = Get-EncodedName $raiz

    $r = Get-ProjectName -encoded 'c--Users-fulano-projetos-alpha' -repoRoot $fake -scanRoots $roots
    Check 'SOURCE.txt resolve nome e caminho (com Trim)' ($r.Name -eq 'alpha' -and $r.SourcePath -eq 'C:\Users\fulano\projetos\alpha')

    $r = Get-ProjectName -encoded 'c--Users-fulano-projetos-beta-core' -repoRoot $fake -scanRoots $roots
    Check 'SOURCE.txt duplicado: vence a primeira pasta em ordem' ($r.Name -eq 'beta-dup')

    $r = Get-ProjectName -encoded "$encRaiz-gamma-proj" -repoRoot $fake -scanRoots $roots
    Check 'walk no scan root' ($r.Name -eq 'gamma_proj' -and $r.SourcePath -eq (Join-Path $raiz 'gamma_proj'))

    Check 'codigo da raiz do disco, com e sem barra' ((Get-CodigoDaPasta 'D:\') -eq 'd--' -and (Get-CodigoDaPasta 'D:') -eq 'd--' -and (Get-CodigoDaPasta 'D:\dev\') -eq 'd--dev')
    New-Item -ItemType Directory -Force -Path (Join-Path $raiz 'LISTA-COMPRAS') | Out-Null
    Check "o nome vem como esta gravado na copia ($((Get-ProjectName -encoded "$encRaiz-LISTA-COMPRAS" -repoRoot $fake -scanRoots $roots).Name))" ((Get-ProjectName -encoded "$encRaiz-LISTA-COMPRAS" -repoRoot $fake -scanRoots $roots).Name -ceq 'Lista-Compras')
    Remove-Item (Join-Path $raiz 'LISTA-COMPRAS')
    $script:ProjectNameCache.Clear()

    $r = Get-ProjectName -encoded "$encRaiz-admin-core" -repoRoot $fake -scanRoots $roots
    Check "sem a pasta de origem, casa com a pasta do backup de mesmo nome codificado ($($r.Name))" ($r.Name -eq 'admin.core' -and -not $r.SourcePath)
    Check 'pasta do backup com SOURCE.txt de outra maquina e de outra maquina' (Test-OtherMachineProject $r $bp)

    $r = Get-ProjectName -encoded "$encRaiz-Lista-Compras" -repoRoot $fake -scanRoots $roots
    Check "casa com pasta do backup sem SOURCE.txt ($($r.Name))" ($r.Name -eq 'Lista-Compras')
    Check 'pasta do backup sem SOURCE.txt continua desta maquina' (-not (Test-OtherMachineProject $r $bp))

    $r = Get-ProjectName -encoded "$encRaiz-novo-proj-x" -repoRoot $fake -scanRoots $roots
    Check "sem casamento, usa o nome inteiro relativo ao scan root ($($r.Name))" ($r.Name -eq 'novo-proj-x' -and -not $r.SourcePath)
    Check 'projeto novo sem pasta no backup e desta maquina' (-not (Test-OtherMachineProject $r $bp))

    $r = Get-ProjectName -encoded 'c--Users-fulano-projetos-alpha' -repoRoot $fake -scanRoots $roots
    Check 'projeto achado pelo SOURCE.txt e desta maquina' (-not (Test-OtherMachineProject $r $bp))

    $r = Get-ProjectName -encoded "$encRaiz-dup-x" -repoRoot $fake -scanRoots $roots
    Check "duas pastas com o mesmo nome codificado nao decidem sozinhas ($($r.Name))" ($r.Name -eq 'dup-x')

    $r = Get-ProjectName -encoded ((Get-EncodedName $env:USERPROFILE) + '-Downloads-boo-mas-main') -repoRoot $fake -scanRoots $roots
    Check "fora dos scan roots, usa o nome relativo ao perfil ($($r.Name))" ($r.Name -eq 'Downloads-boo-mas-main')

    $r = Get-ProjectName -encoded 'c--capybara-teste-nao-existe-zeta' -repoRoot $fake -scanRoots $roots
    Check "fora de tudo, usa o nome inteiro sem a unidade ($($r.Name))" ($r.Name -eq 'capybara-teste-nao-existe-zeta' -and -not $r.SourcePath)

    $travas = @(Get-ChildItem $bp -Recurse -Filter 'SOURCE.txt' | ForEach-Object { [IO.File]::Open($_.FullName, 'Open', 'Read', 'None') })
    try {
        $erro = $null
        try {
            $r = Get-ProjectName -encoded 'c--capybara-teste-nao-existe-omega' -repoRoot $fake -scanRoots $roots
        } catch { $erro = $_ }
        Check "nao rele os SOURCE.txt na mesma execucao ($erro)" (-not $erro -and $r.Name -eq 'capybara-teste-nao-existe-omega')

        $erro = $null
        try {
            $r = Get-ProjectName -encoded 'c--Users-fulano-projetos-alpha' -repoRoot $fake -scanRoots $roots
        } catch { $erro = $_ }
        Check "repete o resultado sem reler ($erro)" (-not $erro -and $r.Name -eq 'alpha')
    } finally {
        $travas | ForEach-Object { $_.Dispose() }
    }
} finally {
    Remove-Item $base -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "==== test-project-name ====" -ForegroundColor Cyan
Write-Host "passed: $passed" -ForegroundColor Green
Write-Host "failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
