# discover.ps1 - Descobre TODOS os projetos do PC (Claude memory + filesystem scan)
#
# 3 modos:
#   default     - lista projetos com memoria em ~/.claude/projects/ + escaneia scan_roots
#   --deep      - escaneia tambem os discovery.scan_paths configurados em sources.json
#   --ultra-deep - sem limite de profundidade (pesado, ~minutos)
#
# Classifica cada projeto em:
#   [BK] Backed up no git
#   [LM] Local memory mas drift no backup
#   [NS] Tem memoria mas source path nao resolvido (skills/agents perdidos)
#   [NM] Pasta projeto sem memoria ainda (candidato)
#
# Output: tabela com totais no fim.

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$deep = ($args -contains '--deep') -or ($args -contains '--ultra-deep')
$ultra = $args -contains '--ultra-deep'
$showHelp = $args -contains '--help' -or $args -contains '-h'

if ($showHelp) {
    Write-Host "Uso:" -ForegroundColor Yellow
    Write-Host "  discover.cmd                   modo default (rapido)"
    Write-Host "  discover.cmd --deep            escaneia drives configurados (medio)"
    Write-Host "  discover.cmd --ultra-deep      sem limite de profundidade (pesado)"
    exit 0
}

$claudeProjects = Join-Path $env:USERPROFILE ".claude\projects"
$cfg = Read-SourcesConfig $repoRoot
$discCfg = Get-DiscoveryConfig $repoRoot
$bpRoot = Get-MemoryPath $repoRoot "backups\projects"
$selfName = Split-Path $repoRoot -Leaf

Write-Host ""
Write-Host "==== capybara discover ====" -ForegroundColor Cyan
Write-Host "Scan roots: $($cfg.scan_roots -join '; ')"
if ($deep) {
    Write-Host "Discovery scan paths ($(if ($ultra) {'ultra-deep'} else {'depth '+$discCfg.max_depth})): $($discCfg.scan_paths -join '; ')"
}
Write-Host ""

# Coleta 1: tudo em ~/.claude/projects/
$claudeData = @{}
$encodedDirs = @(Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[A-Za-z]--' })
foreach ($ed in $encodedDirs) {
    $info = Get-ProjectName -encoded $ed.Name -repoRoot $repoRoot -scanRoots $cfg.scan_roots
    $projName = $info.Name
    if ($projName -eq $selfName) { continue }

    $memDir = Join-Path $ed.FullName "memory"
    $memCount = if (Test-Path $memDir) { @(Get-ChildItem $memDir -File -ErrorAction SilentlyContinue).Count } else { 0 }
    $backupDir = [System.IO.Path]::Combine($bpRoot, $projName, "memory")
    $hasBackup = Test-Path $backupDir

    $status = '?'
    if ($memCount -eq 0) {
        $status = '[--]'
    } elseif (-not $info.SourcePath) {
        $status = '[NS]'
    } elseif ($hasBackup) {
        $status = '[BK]'
    } else {
        $status = '[LM]'
    }

    $claudeData[$projName] = @{
        EncodedDir = $ed.FullName
        Source = $info.SourcePath
        MemCount = $memCount
        HasBackup = $hasBackup
        Status = $status
    }
}

# Coleta 2: pastas com markers de projeto via filesystem scan
$fsProjects = @{}
$scanTargets = @()
foreach ($r in $cfg.scan_roots) { if ($r -and (Test-Path $r)) { $scanTargets += $r } }
if ($deep) {
    foreach ($r in $discCfg.scan_paths) { if ($r -and (Test-Path $r) -and $scanTargets -notcontains $r) { $scanTargets += $r } }
}
$maxDepth = if ($ultra) { 999 } else { $discCfg.max_depth }

Write-Host "Escaneando $($scanTargets.Count) path(s)..." -ForegroundColor DarkGray
foreach ($target in $scanTargets) {
    $found = @(Find-ProjectDirs -root $target -markers $discCfg.markers -excludePatterns $discCfg.exclude -maxDepth $maxDepth)
    foreach ($f in $found) {
        $name = Get-NomeDaCopia $f $repoRoot $cfg.scan_roots
        if ($name -eq $selfName) { continue }
        if (-not $fsProjects.ContainsKey($name)) {
            $fsProjects[$name] = $f
        }
    }
}

# Merge: para cada FS project, ver se ja tem claudeData
foreach ($fsName in $fsProjects.Keys) {
    if (-not $claudeData.ContainsKey($fsName)) {
        $claudeData[$fsName] = @{
            EncodedDir = $null
            Source = $fsProjects[$fsName]
            MemCount = 0
            HasBackup = $false
            Status = '[NM]'
        }
    } elseif (-not $claudeData[$fsName].Source) {
        # FS achou source pra projeto que decoder nao tinha
        $claudeData[$fsName].Source = $fsProjects[$fsName]
        if ($claudeData[$fsName].MemCount -gt 0 -and $claudeData[$fsName].Status -eq '[NS]') {
            $claudeData[$fsName].Status = if ($claudeData[$fsName].HasBackup) { '[BK]' } else { '[LM]' }
        }
    }
}

# Render
$totals = @{ BK = 0; LM = 0; NS = 0; NM = 0; '--' = 0 }
$sorted = $claudeData.GetEnumerator() | Sort-Object { $_.Value.Status }, Name
Write-Host ""
Write-Host ("{0,-4} {1,-32} {2,4} {3}" -f 'Cat', 'Projeto', 'Mem', 'Source')  -ForegroundColor Cyan
Write-Host ("-" * 100)
foreach ($entry in $sorted) {
    $name = $entry.Key
    $d = $entry.Value
    $shortStatus = $d.Status.Trim('[',']')
    if ($totals.ContainsKey($shortStatus)) { $totals[$shortStatus]++ }
    $color = switch ($d.Status) {
        '[BK]' { 'Green' }
        '[LM]' { 'Yellow' }
        '[NS]' { 'Magenta' }
        '[NM]' { 'DarkCyan' }
        default { 'Gray' }
    }
    $srcDisplay = if ($d.Source) { $d.Source } else { '(nao resolvido)' }
    Write-Host ("{0,-4} {1,-32} {2,4} {3}" -f $d.Status, $name, $d.MemCount, $srcDisplay) -ForegroundColor $color
}

Write-Host ""
Write-Host "Total: $($claudeData.Count) projeto(s)" -ForegroundColor Cyan
Write-Host "  [BK] Backed up:                    $($totals.BK)" -ForegroundColor Green
Write-Host "  [LM] Local memory, drift no backup: $($totals.LM)" -ForegroundColor Yellow
Write-Host "  [NS] Memory mas source no resolvido: $($totals.NS)" -ForegroundColor Magenta
Write-Host "  [NM] Sem memoria ainda (candidato):  $($totals.NM)" -ForegroundColor DarkCyan
Write-Host "  [--] Sem memoria (vazio):            $($totals['--'])" -ForegroundColor Gray

if ($totals.NS -gt 0) {
    Write-Host ""
    Write-Host "DICA: projetos [NS] tem memoria backupeada mas o source path nao foi resolvido," -ForegroundColor Yellow
    Write-Host "      entao skills/agents/commands locais podem nao estar no backup." -ForegroundColor Yellow
    Write-Host "      Rode: add-project.cmd <caminho-do-projeto>" -ForegroundColor Yellow
}
if ($totals.LM -gt 0) {
    Write-Host ""
    Write-Host "DICA: projetos [LM] tem memoria local nao sincronizada. Rode: sync.cmd" -ForegroundColor Yellow
}
if (-not $deep -and $totals.NM -eq 0) {
    Write-Host ""
    Write-Host "DICA: rode com --deep pra escanear drives configurados em sources.json (acha projetos sem memoria ainda)" -ForegroundColor DarkGray
}
Write-Host ""
exit 0
