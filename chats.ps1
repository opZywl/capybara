# chats.ps1 - Backup/restore/status manual das conversas .jsonl do Claude Code (RAW).
#
# Modos:
#   status   (default) tabela: chats locais x backupeados, e quais estao no escopo
#   backup             captura + commit + push (delega pro sync.ps1, que ja inclui chats)
#   restore            copia capybara-memory/backups/projects/*/chats/*.jsonl -> ~/.claude/projects/<encoded-local>/
#
# Escopo de captura: sources.json -> chat_projects (lista de nomes de projeto).
# O backup rotineiro e automatico (sync.ps1 / hook SessionEnd). Este script e o
# atalho manual, util no OUTRO PC pra puxar os chats sem rodar o setup inteiro.
# Arquivos grandes (>100MB) vao via Git LFS (ver .gitattributes).

param([string]$mode = 'status')

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
. "$repoRoot\lib-chats.ps1"

$claudeHome = Join-Path $env:USERPROFILE ".claude"
$claudeProjects = Join-Path $claudeHome "projects"
$bpRoot = Get-MemoryPath $repoRoot "backups\projects"
$cfg = Read-SourcesConfig $repoRoot
$chatProjects = @($cfg.chat_projects)

function Format-MB($bytes) { "{0:N1}MB" -f ($bytes / 1MB) }

function Resolve-LocalProject {
    param([string]$projName)
    $srcFile = Join-Path (Join-Path $bpRoot $projName) "SOURCE.txt"
    if (Test-Path $srcFile) {
        $cached = (Get-Content $srcFile -Raw -ErrorAction SilentlyContinue).Trim()
        if ($cached -and (Test-Path $cached)) { return $cached }
    }
    foreach ($root in $cfg.scan_roots) {
        $cand = Join-Path $root $projName
        if (Test-Path $cand) { return $cand }
    }
    return $null
}

switch ($mode.ToLower()) {
    'backup' {
        Write-Host "Backup de chats delega pro sync (captura + commit + push)..." -ForegroundColor Cyan
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "sync.ps1") @args
        exit $LASTEXITCODE
    }
    'restore' {
        $bloqueio = Get-MemoriaBloqueio $repoRoot
        if ($bloqueio) {
            Write-Host "[chats] $bloqueio" -ForegroundColor Yellow
            exit 1
        }
        $bpRoot = Get-BackupProjects $repoRoot
        Write-Host "=== Restore de chats (backups -> ~/.claude/projects, add-only) ===" -ForegroundColor Cyan
        $projects = @(Get-ChildItem $bpRoot -Directory -ErrorAction SilentlyContinue)
        $totalRestored = 0
        foreach ($p in $projects) {
            $chatsDir = Join-Path $p.FullName "chats"
            if (-not (Test-Path $chatsDir)) { continue }
            $target = Resolve-LocalProject $p.Name
            if (-not $target) {
                Write-Host "  - $($p.Name): projeto nao encontrado neste PC (pula; clone e rode de novo)" -ForegroundColor DarkYellow
                continue
            }
            $encoded = Get-EncodedName $target
            $liveDir = Join-Path $claudeProjects $encoded
            $n = Restore-ProjectChats $chatsDir $liveDir $false
            if ($n -gt 0) {
                Write-Host "  - $($p.Name): $n chats -> ~/.claude/projects/$encoded" -ForegroundColor Green
                $totalRestored += $n
            } else {
                Write-Host "  - $($p.Name): nada novo (ja restaurado)" -ForegroundColor DarkGray
            }
        }
        Write-Host ""
        Write-Host "Restore concluido: $totalRestored chats copiados." -ForegroundColor Green
        Write-Host "(Se algum for LFS e vier como ponteiro, rode git lfs pull dentro do capybara-memory)" -ForegroundColor DarkGray
    }
    default {
        Write-Host "=== Chats: local (.jsonl) x backup ===" -ForegroundColor Cyan
        Write-Host "Escopo de captura (chat_projects): $(if ($chatProjects.Count) { $chatProjects -join ', ' } else { '(vazio)' })" -ForegroundColor DarkGray
        Write-Host ""
        $encodedDirs = @(Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[A-Za-z]--' })
        $locTotal = 0; $locBytes = 0; $bkTotal = 0
        foreach ($ed in ($encodedDirs | Sort-Object Name)) {
            $local = @(Get-ChildItem $ed.FullName -File -Filter '*.jsonl' -ErrorAction SilentlyContinue)
            if ($local.Count -eq 0) { continue }
            $lb = ($local | Measure-Object Length -Sum).Sum
            $info = Get-ProjectName -encoded $ed.Name -repoRoot $repoRoot -scanRoots $cfg.scan_roots
            $chatsDir = [System.IO.Path]::Combine($bpRoot, $info.Name, "chats")
            $bk = @(Get-ChildItem $chatsDir -File -Filter '*.jsonl' -ErrorAction SilentlyContinue)
            $inScope = if ($chatProjects -contains $info.Name) { "escopo" } else { "-" }
            Write-Host ("  {0,-34} local {1,3} ({2,10})  backup {3,3}   {4}" -f $info.Name, $local.Count, (Format-MB $lb), $bk.Count, $inScope)
            $locTotal += $local.Count; $locBytes += $lb; $bkTotal += $bk.Count
        }
        Write-Host ""
        Write-Host ("Totais: {0} chats locais ({1}) | {2} backupeados" -f $locTotal, (Format-MB $locBytes), $bkTotal) -ForegroundColor Cyan
        Write-Host ""
        Write-Host "backup: chats.cmd backup   |   restaurar no outro PC: chats.cmd restore" -ForegroundColor DarkGray
    }
}
