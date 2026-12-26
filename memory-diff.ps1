# memory-diff.ps1 - Diff entre source e backup de uma memoria especifica
#
# Uso:
#   memory-diff.cmd <projeto> <nome-memoria>
#   memory-diff.cmd <projeto>                    # lista memorias do projeto

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

if ($args.Count -eq 0 -or $args -contains '--help') {
    Write-Host "Uso:" -ForegroundColor Yellow
    Write-Host "  memory-diff.cmd <projeto> <memoria.md>   mostra diff"
    Write-Host "  memory-diff.cmd <projeto>                lista memorias"
    exit 1
}

$projName = $args[0]
$bp = Join-Path (Get-BackupProjects $repoRoot) $projName
if (-not (Test-Path $bp)) {
    Write-Host "Projeto nao existe no backup: $projName" -ForegroundColor Red
    exit 1
}

$cfg = Read-SourcesConfig $repoRoot
$srcPath = Find-ProjetoLocal $projName $bp $cfg
if (-not $srcPath) {
    Write-Host "Nao achei a pasta de $projName neste PC. Para indicar: add-project.cmd <pasta> --nome $projName" -ForegroundColor Red
    exit 1
}

$encoded = Get-CodigoDaPasta $srcPath
$srcMem = Join-Path $env:USERPROFILE ".claude\projects\$encoded\memory"

function Show-Arquivos([string]$pasta) {
    Get-ChildItem -LiteralPath $pasta -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  $($_.FullName.Substring($pasta.Length + 1))" }
}

if ($args.Count -eq 1) {
    Write-Host "Memorias em $bp\memory\:" -ForegroundColor Cyan
    Show-Arquivos (Join-Path $bp "memory")
    Write-Host ""
    Write-Host "Memorias em $srcMem\ (source):" -ForegroundColor Cyan
    Show-Arquivos $srcMem
    exit 0
}

$memName = $args[1]
$srcFile = Join-Path $srcMem $memName
$dstFile = Join-Path $bp "memory\$memName"

$srcExists = Test-Path $srcFile
$dstExists = Test-Path $dstFile

if (-not $srcExists -and -not $dstExists) {
    Write-Host "Memoria '$memName' nao existe nem no source nem no backup." -ForegroundColor Red
    exit 1
}
if (-not $srcExists) {
    Write-Host "(source: $srcFile NAO existe - so no backup)" -ForegroundColor Yellow
    Get-Content $dstFile
    exit 0
}
if (-not $dstExists) {
    Write-Host "(backup: $dstFile NAO existe - so no source)" -ForegroundColor Yellow
    Get-Content $srcFile
    exit 0
}

$hSrc = (Get-FileHash $srcFile).Hash
$hDst = (Get-FileHash $dstFile).Hash
if ($hSrc -eq $hDst) {
    Write-Host "IDENTICOS (SHA-256 match)" -ForegroundColor Green
    exit 0
}

Write-Host "Source: $srcFile" -ForegroundColor Cyan
Write-Host "Backup: $dstFile" -ForegroundColor Cyan
Write-Host ""
$srcLines = Get-Content $srcFile
$dstLines = Get-Content $dstFile
$diff = Compare-Object $srcLines $dstLines -SyncWindow 1000
foreach ($d in $diff) {
    if ($d.SideIndicator -eq '<=') {
        Write-Host "+ $($d.InputObject)" -ForegroundColor Green
    } else {
        Write-Host "- $($d.InputObject)" -ForegroundColor Red
    }
}
