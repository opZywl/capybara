# search-memory.ps1 - Busca full-text nas memorias do Claude Code.
#
# Procura em ~/.claude/projects/*/memory/*.md (source autoritativo).
# Mostra projeto, arquivo, linha, trecho. Case-insensitive por padrao.
#
# Uso:
#   search-memory.cmd "termo"             busca case-insensitive
#   search-memory.cmd -CaseSensitive "X"  case-sensitive
#   search-memory.cmd --backup "termo"    busca no capybara-memory (versionado) ao inves do source
#   search-memory.cmd --regex "rege.x"    interpreta como regex

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$caseSensitive = $false
$useBackup = $false
$useRegex = $false
$term = $null
for ($i = 0; $i -lt $args.Count; $i++) {
    switch ($args[$i]) {
        '-CaseSensitive' { $caseSensitive = $true }
        '--case' { $caseSensitive = $true }
        '--backup' { $useBackup = $true }
        '--regex' { $useRegex = $true }
        '--help' { $term = '__help__' }
        default { if (-not $term) { $term = $args[$i] } }
    }
}

if (-not $term -or $term -eq '__help__') {
    Write-Host "Uso:" -ForegroundColor Yellow
    Write-Host "  search-memory.cmd `"<termo>`"                busca case-insensitive no source"
    Write-Host "  search-memory.cmd --case `"<termo>`"         case-sensitive"
    Write-Host "  search-memory.cmd --backup `"<termo>`"       busca no capybara-memory (versionado)"
    Write-Host "  search-memory.cmd --regex `"<padrao>`"       interpreta como regex"
    exit 1
}

if ($useBackup) {
    $searchRoot = Get-BackupProjects $repoRoot
    $sourceLabel = "capybara-memory/backups/"
} else {
    $searchRoot = Join-Path $env:USERPROFILE ".claude\projects"
    $sourceLabel = "~/.claude/projects/"
}

if (-not (Test-Path $searchRoot)) {
    Write-Host "Diretorio nao existe: $searchRoot" -ForegroundColor Red
    exit 1
}

Write-Host "Buscando `"$term`" em $sourceLabel" -ForegroundColor Cyan
Write-Host ("=" * 70)
Write-Host ""

$cfg = Read-SourcesConfig $repoRoot
$matches = @()
$files = if ($useBackup) {
    Get-ChildItem $searchRoot -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -like '*\memory\*' }
} else {
    Get-ChildItem $searchRoot -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -like '*\memory\*' }
}

foreach ($file in $files) {
    $rel = $file.FullName.Substring($searchRoot.Length).TrimStart('\','/')
    # Extract project name and memory file
    $parts = $rel -split '[\\\/]'
    if ($useBackup) {
        $projName = $parts[0]
        $memFile = $parts[-1]
    } else {
        $encoded = $parts[0]
        $info = Get-ProjectName -encoded $encoded -repoRoot $repoRoot -scanRoots $cfg.scan_roots
        $projName = $info.Name
        $memFile = $parts[-1]
    }

    $params = @{ Pattern = $term; Path = $file.FullName }
    if (-not $useRegex) { $params.SimpleMatch = $true }
    $params.CaseSensitive = $caseSensitive
    $hits = Select-String @params -ErrorAction SilentlyContinue
    if (-not $hits) { continue }

    foreach ($hit in $hits) {
        $matches += [PSCustomObject]@{
            Project = $projName
            File = $memFile
            Line = $hit.LineNumber
            Text = $hit.Line.Trim()
            FullPath = $file.FullName
        }
    }
}

if ($matches.Count -eq 0) {
    Write-Host "Nenhuma ocorrencia encontrada." -ForegroundColor Yellow
    exit 0
}

$grouped = $matches | Group-Object Project | Sort-Object Name
foreach ($g in $grouped) {
    Write-Host "## $($g.Name) ($($g.Count) ocorrencia(s))" -ForegroundColor Cyan
    $byFile = $g.Group | Group-Object File | Sort-Object Name
    foreach ($f in $byFile) {
        Write-Host "  $($f.Name):" -ForegroundColor White
        foreach ($m in $f.Group) {
            $highlighted = $m.Text
            if (-not $useRegex) {
                $idx = $highlighted.ToLower().IndexOf($term.ToLower())
                if ($idx -ge 0) {
                    $before = $highlighted.Substring(0, $idx)
                    $match = $highlighted.Substring($idx, $term.Length)
                    $after = $highlighted.Substring($idx + $term.Length)
                    Write-Host ("    L{0}: " -f $m.Line) -NoNewline -ForegroundColor DarkGray
                    Write-Host $before -NoNewline
                    Write-Host $match -NoNewline -ForegroundColor Yellow
                    Write-Host $after
                    continue
                }
            }
            Write-Host ("    L{0}: {1}" -f $m.Line, $highlighted)
        }
    }
    Write-Host ""
}

Write-Host ("Total: {0} ocorrencia(s) em {1} arquivo(s), {2} projeto(s)." -f $matches.Count, ($matches | Group-Object FullPath).Count, $grouped.Count) -ForegroundColor Green
