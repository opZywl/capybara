# health.ps1 - Relatorio de saude do backup de memorias.
#
# Detecta:
#   - Memorias com >N dias sem update (default 90)
#   - Frontmatter invalido ou faltando
#   - description ausente
#   - type invalido (deve ser user/feedback/project/reference)
#   - Duplicatas entre projetos (mesmo nome, conteudo diferente)
#   - Projetos no backup sem SOURCE.txt
#
# Flags:
#   --days N     define o limiar de "antigo" (default 90)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$days = 90
for ($i = 0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '--days' -and $i+1 -lt $args.Count) {
        $days = [int]$args[$i+1]
    }
}

$bpRoot = Get-BackupProjects $repoRoot
$cutoff = (Get-Date).AddDays(-$days)
$validTypes = @('user','feedback','project','reference')

$issues = @{
    Old = @()
    NoFrontmatter = @()
    NoDescription = @()
    InvalidType = @()
    NoSourceTxt = @()
    Duplicates = @{}
}

$projects = @(Get-ChildItem $bpRoot -Directory -ErrorAction SilentlyContinue)
foreach ($p in $projects) {
    $memDir = Join-Path $p.FullName "memory"
    if (-not (Test-Path $memDir)) { continue }

    if (-not (Test-Path (Join-Path $p.FullName "SOURCE.txt"))) {
        $issues.NoSourceTxt += $p.Name
    }

    Get-ChildItem $memDir -File -Filter '*.md' | Where-Object { $_.Name -ne 'MEMORY.md' } | ForEach-Object {
        $key = "$($p.Name)/$($_.Name)"
        if ($_.LastWriteTime -lt $cutoff) {
            $issues.Old += [PSCustomObject]@{ key = $key; days = [int]((Get-Date) - $_.LastWriteTime).TotalDays }
        }

        $lines = Get-Content $_.FullName -ErrorAction SilentlyContinue
        if (-not $lines -or $lines.Count -lt 2 -or $lines[0] -ne '---') {
            $issues.NoFrontmatter += $key
        } else {
            $desc = Get-FrontmatterField -filePath $_.FullName -field 'description'
            if (-not $desc) { $issues.NoDescription += $key }
            $type = Get-FrontmatterField -filePath $_.FullName -field 'type'
            if (-not $type -or $validTypes -notcontains $type) {
                $issues.InvalidType += "$key (type=$type)"
            }
        }

        if (-not $issues.Duplicates.ContainsKey($_.Name)) { $issues.Duplicates[$_.Name] = @() }
        $hash = (Get-FileHash -Algorithm SHA256 $_.FullName).Hash
        $issues.Duplicates[$_.Name] += [PSCustomObject]@{ Project = $p.Name; Hash = $hash }
    }
}

Write-Host "==== Memory health report ====" -ForegroundColor Cyan
Write-Host "Cutoff: $days dias ($cutoff)"
Write-Host ""

if ($issues.Old.Count -gt 0) {
    Write-Host "--- Memorias antigas (>$days dias) ---" -ForegroundColor Yellow
    $issues.Old | Sort-Object { $_.days } -Descending | ForEach-Object {
        Write-Host ("  {0,4}d  {1}" -f $_.days, $_.key)
    }
    Write-Host ""
}

if ($issues.NoFrontmatter.Count -gt 0) {
    Write-Host "--- Sem frontmatter YAML ---" -ForegroundColor Red
    $issues.NoFrontmatter | ForEach-Object { Write-Host "  $_" }
    Write-Host ""
}

if ($issues.NoDescription.Count -gt 0) {
    Write-Host "--- Sem campo description: ---" -ForegroundColor Yellow
    $issues.NoDescription | ForEach-Object { Write-Host "  $_" }
    Write-Host ""
}

if ($issues.InvalidType.Count -gt 0) {
    Write-Host "--- type invalido (esperado: user/feedback/project/reference) ---" -ForegroundColor Red
    $issues.InvalidType | ForEach-Object { Write-Host "  $_" }
    Write-Host ""
}

$realDups = @{}
foreach ($name in $issues.Duplicates.Keys) {
    $entries = $issues.Duplicates[$name]
    if ($entries.Count -gt 1) {
        $hashes = $entries | Select-Object -ExpandProperty Hash -Unique
        $allEqual = ($hashes.Count -eq 1)
        $realDups[$name] = @{ Entries = $entries; Equal = $allEqual }
    }
}
if ($realDups.Count -gt 0) {
    Write-Host "--- Mesmo nome em mais de 1 projeto ---" -ForegroundColor Yellow
    foreach ($name in $realDups.Keys | Sort-Object) {
        $info = $realDups[$name]
        $label = if ($info.Equal) { "(conteudo identico)" } else { "(CONTEUDO DIFERENTE)" }
        Write-Host "  $name $label" -ForegroundColor $(if ($info.Equal) { 'DarkGray' } else { 'Red' })
        $info.Entries | ForEach-Object { Write-Host "    - $($_.Project)" }
    }
    Write-Host ""
}

if ($issues.NoSourceTxt.Count -gt 0) {
    Write-Host "--- Projetos sem SOURCE.txt ---" -ForegroundColor Yellow
    $issues.NoSourceTxt | ForEach-Object { Write-Host "  $_ (rode sync.cmd pra gerar)" }
    Write-Host ""
}

$totalIssues = $issues.Old.Count + $issues.NoFrontmatter.Count + $issues.NoDescription.Count + $issues.InvalidType.Count + $issues.NoSourceTxt.Count + $realDups.Count
if ($totalIssues -eq 0) {
    Write-Host "Saude OK - sem issues detectadas." -ForegroundColor Green
} else {
    Write-Host "Total: $totalIssues categoria(s) com issues." -ForegroundColor Yellow
}
