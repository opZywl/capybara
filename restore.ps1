# restore.ps1 - Restaura memoria de UM projeto especifico do backup
# (ou de todos com --all).
#
# Uso:
#   restore.cmd <nome-projeto>
#   restore.cmd --all
#   restore.cmd --list

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

if ($args.Count -eq 0 -or $args -contains '--help') {
    Write-Host "Uso:" -ForegroundColor Yellow
    Write-Host "  restore.cmd <nome-projeto>   restaura memoria de um projeto"
    Write-Host "  restore.cmd --all            restaura todos"
    Write-Host "  restore.cmd --list           lista projetos disponiveis no backup"
    exit 1
}

$bpRoot = Get-BackupProjects $repoRoot
$cfg = Read-SourcesConfig $repoRoot

if ($args -contains '--list') {
    Get-ChildItem $bpRoot -Directory | ForEach-Object {
        $hasMemory = @(Get-ChildItem -LiteralPath (Join-Path $_.FullName "memory") -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count -gt 0
        $srcFile = Join-Path $_.FullName "SOURCE.txt"
        $src = if (Test-Path $srcFile) { (Get-Content $srcFile -Raw).Trim() } else { "(sem SOURCE.txt)" }
        $memMark = if ($hasMemory) { "memory" } else { "      " }
        "{0,-30} {1}  source: {2}" -f $_.Name, $memMark, $src
    }
    exit 0
}

$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    Write-Host "[restore] $bloqueio" -ForegroundColor Yellow
    exit 1
}

function Restore-One($projName) {
    $bp = Join-Path $bpRoot $projName
    if (-not (Test-Path $bp)) {
        Write-Host "ERRO: projeto nao existe no backup: $projName" -ForegroundColor Red
        return $false
    }

    $srcPath = Find-ProjetoLocal $projName $bp $cfg
    if (-not $srcPath) {
        $srcPath = Join-Path @($cfg.scan_roots)[0] $projName
        Write-Host "AVISO: a pasta de $projName nao esta neste PC. A memoria vai valer quando o projeto estiver em $srcPath" -ForegroundColor Yellow
        Write-Host "       Vai ficar em outra pasta? Baixe o projeto, rode add-project.cmd <pasta> --nome $projName e restaure de novo." -ForegroundColor Yellow
    }
    $encoded = Get-CodigoDaPasta $srcPath
    $dstMemory = Join-Path $env:USERPROFILE ".claude\projects\$encoded\memory"

    Write-Host "Restaurando $projName -> $dstMemory"
    if (-not (Test-Path $dstMemory)) { New-Item -ItemType Directory -Force -Path $dstMemory | Out-Null }

    $srcMem = Join-Path $bp "memory"
    if (Test-Path $srcMem) {
        $arquivos = @(Get-ChildItem -LiteralPath $srcMem -Recurse -File)
        foreach ($a in $arquivos) {
            $destino = Join-Path $dstMemory $a.FullName.Substring($srcMem.Length + 1)
            New-Item -ItemType Directory -Force -Path (Split-Path $destino -Parent) | Out-Null
            Copy-Item -LiteralPath $a.FullName -Destination $destino -Force
        }
        Write-Host "  memory: $($arquivos.Count) arquivos" -ForegroundColor Green
    }

    if (Test-Path $srcPath) {
        foreach ($sub in @('skills','agents','commands')) {
            $srcSub = Join-Path $bp $sub
            if (-not (Test-Path $srcSub)) { continue }
            $count = @(Get-ChildItem $srcSub -Recurse -File).Count
            if ($count -eq 0) { continue }
            $dstSub = Join-Path $srcPath ".claude\$sub"
            if (-not (Test-Path $dstSub)) { New-Item -ItemType Directory -Force -Path $dstSub | Out-Null }
            Copy-Item -Path "$srcSub\*" -Destination $dstSub -Recurse -Force
            Write-Host "  .claude/${sub}: $count arquivos" -ForegroundColor Green
        }
    }
    return $true
}

if ($args -contains '--all') {
    $all = Get-ChildItem $bpRoot -Directory
    foreach ($p in $all) { Restore-One $p.Name }
    Write-Host ""
    Write-Host "Restore --all completo." -ForegroundColor Green
} else {
    $proj = $args[0]
    if (Restore-One $proj) {
        Write-Host ""
        Write-Host "Restore de '$proj' completo." -ForegroundColor Green
    }
}
