# status.ps1 - Dashboard do estado do backup
#
# Mostra:
#   - Diff source vs backup por projeto (drift vermelho, tracked upstream cinza)
#   - Ultimo sync commit
#   - Estado git (ahead/behind, dirty)
#   - Hook SessionEnd instalado?
#   - Skills Capybara instaladas?
#   - sources.json scan_roots
#   - Ultimas 5 entradas de logs/sync.log

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$claudeHome = Join-Path $env:USERPROFILE ".claude"
$claudeProjects = Join-Path $claudeHome "projects"
$claudeSettings = Join-Path $claudeHome "settings.json"

function Compare-Dir($src, $dst) {
    $r = @{ added = 0; changed = 0; removed = 0; equal = 0 }
    $srcFiles = @{}
    if (Test-Path $src) {
        Get-ChildItem $src -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($src.Length).TrimStart('\','/')
            $srcFiles[$rel] = (Get-FileHash -Algorithm SHA256 $_.FullName).Hash
        }
    }
    $dstFiles = @{}
    if (Test-Path $dst) {
        Get-ChildItem $dst -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($dst.Length).TrimStart('\','/')
            if ($rel -eq 'SOURCE.txt') { return }
            $dstFiles[$rel] = (Get-FileHash -Algorithm SHA256 $_.FullName).Hash
        }
    }
    foreach ($k in $srcFiles.Keys) {
        if (-not $dstFiles.ContainsKey($k)) { $r.added++ }
        elseif ($srcFiles[$k] -ne $dstFiles[$k]) { $r.changed++ }
        else { $r.equal++ }
    }
    foreach ($k in $dstFiles.Keys) {
        if (-not $srcFiles.ContainsKey($k)) { $r.removed++ }
    }
    return $r
}

function Format-Diff($d) {
    $parts = @()
    if ($d.added -gt 0)   { $parts += "+$($d.added)" }
    if ($d.changed -gt 0) { $parts += "~$($d.changed)" }
    if ($d.removed -gt 0) { $parts += "-$($d.removed)" }
    if ($parts.Count -eq 0) { return "(sync)" }
    return ($parts -join ' ')
}

Write-Host "==== capybara backup status ====" -ForegroundColor Cyan
Write-Host "Repo: $repoRoot"
$memRepo = Get-MemoryRepo $repoRoot
$bloqueio = Get-MemoriaBloqueio $repoRoot
Write-Host "Memorias: $memRepo"
if ($bloqueio) { Write-Host "Envio: parado - $bloqueio" -ForegroundColor Yellow } else { Write-Host "Envio: ligado" -ForegroundColor Green }
$cfg = Read-SourcesConfig $repoRoot
Write-Host "Scan roots: $($cfg.scan_roots -join '; ')"
if ($cfg.extra_projects -and (($cfg.extra_projects.Keys | Measure-Object).Count -gt 0)) {
    Write-Host "Extra projects: $((@($cfg.extra_projects.Keys)) -join ', ')"
}
Write-Host ""

if (-not $bloqueio) {
    Write-Host "--- Diff per projeto (source vs backup) ---" -ForegroundColor Yellow
    $bpRoot = Join-Path $memRepo "backups\projects"
    $anyDrift = $false

    $encodedDirs = @(Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[A-Za-z]--' })
    foreach ($ed in $encodedDirs) {
        $info = Get-ProjectName -encoded $ed.Name -repoRoot $repoRoot -scanRoots $cfg.scan_roots
        $projName = $info.Name
        if ($projName -eq (Split-Path $repoRoot -Leaf)) { continue }

        $srcMemory = Join-Path $ed.FullName "memory"
        $dstMemory = Join-Path $bpRoot "$projName\memory"
        if (-not (Test-OtherMachineProject $info $bpRoot) -and ((Test-Path $srcMemory) -or (Test-Path $dstMemory))) {
            $d = Compare-Dir $srcMemory $dstMemory
            if ($d.added -gt 0 -or $d.changed -gt 0 -or $d.removed -gt 0) {
                $anyDrift = $true
                Write-Host ("  {0,-30} memory:    {1}" -f $projName, (Format-Diff $d)) -ForegroundColor Red
            }
        }

        if ($info.SourcePath) {
            foreach ($sub in @('skills','agents','commands')) {
                $srcSub = Join-Path $info.SourcePath ".claude\$sub"
                $dstSub = Join-Path $bpRoot "$projName\$sub"
                if (-not (Test-Path $srcSub) -and -not (Test-Path $dstSub)) { continue }
                $d2 = Compare-Dir $srcSub $dstSub
                if ($d2.added -gt 0 -or $d2.changed -gt 0 -or $d2.removed -gt 0) {
                    $tracked = Test-TrackedUpstream $info.SourcePath ".claude/$sub"
                    if ($tracked) {
                        Write-Host ("  {0,-30} {1,-10} {2}  (tracked upstream - sync ignora)" -f $projName, $sub, (Format-Diff $d2)) -ForegroundColor DarkGray
                    } else {
                        $anyDrift = $true
                        Write-Host ("  {0,-30} {1,-10} {2}" -f $projName, $sub, (Format-Diff $d2)) -ForegroundColor Red
                    }
                }
            }
        }
    }

    foreach ($sub in @('skills','agents','commands')) {
        $dGlobal = Compare-Dir (Join-Path $claudeHome $sub) (Join-Path $memRepo "backups\global\$sub")
        if ($dGlobal.added -gt 0 -or $dGlobal.changed -gt 0 -or $dGlobal.removed -gt 0) {
            $anyDrift = $true
            Write-Host ("  {0,-30} global/{1}: {2}" -f "(global)", $sub, (Format-Diff $dGlobal)) -ForegroundColor Red
        }
    }
    $srcSettingsH = if (Test-Path $claudeSettings) { (Get-FileHash $claudeSettings).Hash } else { $null }
    $dstSettingsP = Join-Path $memRepo "backups\global\settings.json"
    $dstSettingsH = if (Test-Path $dstSettingsP) { (Get-FileHash $dstSettingsP).Hash } else { $null }
    if ($srcSettingsH -ne $dstSettingsH) {
        $anyDrift = $true
        Write-Host ("  {0,-30} settings.json: drift" -f "(global)") -ForegroundColor Red
    }

    if (-not $anyDrift) {
        Write-Host "  Tudo sincronizado." -ForegroundColor Green
    }
    Write-Host ""
}

Write-Host "--- Git ---" -ForegroundColor Yellow
Push-Location $repoRoot
try {
    $branch = git rev-parse --abbrev-ref HEAD 2>$null
    $statusOut = git status -sb 2>$null
    $lastSync = if (Test-Path -LiteralPath (Get-MemoryPath $repoRoot ".git")) { git -C $memRepo log --pretty=format:'%h %ar  %s' --grep='^sync:' -1 2>$null }
    Write-Host "  Branch: $branch"
    Write-Host "  Status: $($statusOut -split "`n" | Select-Object -First 1)"
    Write-Host "  Ultimo sync: $(if ($lastSync) { $lastSync } else { '(nenhum ainda)' })"
    $dirty = git status --porcelain 2>$null
    if ($dirty) {
        Write-Host "  Dirty files:" -ForegroundColor Red
        $dirty -split "`n" | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
    } else {
        Write-Host "  Working tree limpo." -ForegroundColor Green
    }
} finally { Pop-Location }

Write-Host ""
Write-Host "--- Hook SessionEnd ---" -ForegroundColor Yellow
if (Test-HookEnvio) {
    Write-Host "  Instalado." -ForegroundColor Green
} else {
    Write-Host "  Nao instalado. Para ativar: memoria.cmd ligar" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "--- Skills Capybara ---" -ForegroundColor Yellow
$activeSkills = @(Get-ChildItem (Join-Path $repoRoot "skills") -Directory -Filter "capybara-*" -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName "SKILL.md") })
$installedSkills = @(Get-ChildItem (Join-Path $claudeHome "skills") -Directory -Filter "capybara-*" -ErrorAction SilentlyContinue)
Write-Host "  Ativas no repo: $($activeSkills.Count)"
Write-Host "  Instaladas em ~/.claude/skills: $($installedSkills.Count)"
$sessionStartFound = $false
if (Test-Path $claudeSettings) {
    try {
        $settings = Get-Content $claudeSettings -Raw | ConvertFrom-Json
        $sessionStart = @($settings.hooks.SessionStart)
        foreach ($entry in $sessionStart) {
            if ($entry.command -and $entry.command -like "*agent-hooks*run-hook.cmd*") { $sessionStartFound = $true }
            if ($entry.hooks) {
                foreach ($h in @($entry.hooks)) {
                    if ($h.command -and $h.command -like "*agent-hooks*run-hook.cmd*") { $sessionStartFound = $true }
                }
            }
        }
    } catch {}
}
if ($sessionStartFound) {
    Write-Host "  Hook SessionStart: instalado" -ForegroundColor Green
} else {
    Write-Host "  Hook SessionStart: nao instalado. Para ativar: skills.cmd install" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "--- Ultimas 5 entradas do logs/sync.log ---" -ForegroundColor Yellow
$logFile = Join-Path $repoRoot "logs\sync.log"
if (Test-Path $logFile) {
    Get-Content $logFile -Tail 5 | ForEach-Object { Write-Host "  $_" }
} else {
    Write-Host "  (nenhum log ainda)" -ForegroundColor Yellow
}
Write-Host ""
