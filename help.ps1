# help.ps1 - Lista todos os comandos do capybara com one-liner.
#
# Descoberta automatica: le primeira linha de comentario de cada .ps1
# (formato esperado: "# nome.ps1 - descricao")

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }

# Agrupamento canonico - ordem de aparicao em cada grupo
$groups = [ordered]@{
    'Setup / Bootstrap' = @('bootstrap.ps1', 'setup.ps1', 'install-hook.ps1', 'uninstall-hook.ps1')
    'Memorias' = @('memoria.ps1', 'sync.ps1', 'chats.ps1')
    'Atualizar' = @('update.ps1')
    'Inspecao' = @('status.ps1', 'discover.ps1', 'search-memory.ps1', 'memory-diff.ps1', 'health.ps1')
    'Diagnostico' = @('doctor.ps1')
    'Restore / Snapshot' = @('restore.ps1', 'snapshot.ps1')
    'Config' = @('add-project.ps1')
    'Skills Capybara' = @('skills.ps1')
    'Contas Claude' = @('renew.ps1')
    'Meta' = @('help.ps1')
}

function Get-OneLiner($file) {
    if (-not (Test-Path $file)) { return $null }
    $lines = Get-Content $file -ErrorAction SilentlyContinue -TotalCount 3
    foreach ($l in $lines) {
        # Match "# nome.ps1 - descricao"
        if ($l -match '^#\s*[\w.-]+\s+-\s+(.+)$') {
            return $Matches[1].Trim()
        }
    }
    return ""
}

function Get-CmdName($psName) {
    return ($psName -replace '\.ps1$', '.cmd')
}

Write-Host ""
Write-Host ""
Write-Host "             .---." -ForegroundColor DarkGray
Write-Host "            (o   o)        capybara" -ForegroundColor Cyan
Write-Host "           ( =^=  )        guardiao silencioso do Claude Code" -ForegroundColor DarkGray
Write-Host "          (        )       opZywl" -ForegroundColor DarkGray
Write-Host "          (         )=__" -ForegroundColor DarkGray
Write-Host "          (___)__)__)" -ForegroundColor DarkGray
Write-Host ""
Write-Host "==== capybara - comandos disponiveis ====" -ForegroundColor Cyan
Write-Host "Repo: $repoRoot"
Write-Host ""

$listed = @{}
foreach ($g in $groups.Keys) {
    Write-Host "## $g" -ForegroundColor Yellow
    foreach ($ps in $groups[$g]) {
        $full = Join-Path $repoRoot $ps
        if (-not (Test-Path $full)) { continue }
        $cmd = Get-CmdName $ps
        $desc = Get-OneLiner $full
        Write-Host ("  {0,-22} {1}" -f $cmd, $desc)
        $listed[$ps] = $true
    }
    Write-Host ""
}

# Detectar .ps1 nao categorizados
$allPs = Get-ChildItem $repoRoot -File -Filter '*.ps1' | Where-Object { $_.Name -notlike 'lib-*' -and $_.Name -notlike 'test-*' }
$uncategorized = @($allPs | Where-Object { -not $listed.ContainsKey($_.Name) })
if ($uncategorized.Count -gt 0) {
    Write-Host "## Outros" -ForegroundColor Yellow
    foreach ($u in $uncategorized) {
        $cmd = Get-CmdName $u.Name
        $desc = Get-OneLiner $u.FullName
        Write-Host ("  {0,-22} {1}" -f $cmd, $desc)
    }
    Write-Host ""
}

Write-Host "## Flags comuns" -ForegroundColor Yellow
Write-Host "  memoria.cmd ligar          este PC passa a enviar memorias pro capybara-memory"
Write-Host "  memoria.cmd desligar       este PC para de enviar"
Write-Host "  sync.cmd --dry-run         mostra o que faria sem mudar"
Write-Host "  sync.cmd --pull-first      git pull --rebase antes (multi-maquina)"
Write-Host "  sync.cmd --check-only      exit 1 se drift, 0 se sincronizado"
Write-Host "  sync.cmd --background      silencioso (usado pelo hook)"
Write-Host "  restore.cmd --list         lista projetos no backup"
Write-Host "  restore.cmd --all          restaura todos"
Write-Host "  discover.cmd --deep        escaneia drives configurados em discovery.scan_paths"
Write-Host "  discover.cmd --ultra-deep  scan sem limite de profundidade (pesado)"
Write-Host "  add-project.cmd <path> --watch  adiciona scan_root + discovery (descobrir dali)"
Write-Host "  search-memory.cmd --backup busca no capybara-memory em vez do source"
Write-Host "  search-memory.cmd --regex  interpreta padrao como regex"
Write-Host "  search-memory.cmd --case   case-sensitive"
Write-Host "  health.cmd --days 30       cutoff customizado para memorias antigas"
Write-Host "  snapshot.cmd --force       recria tag mesmo se ja existe"
Write-Host "  bootstrap.cmd --no-hook    pula install-hook"
Write-Host "  update.cmd --force-clean   pull mesmo com dirty (perde mudancas)"
Write-Host "  add-project.cmd <path> --root   adiciona scan_root (varre filhos)"
Write-Host "  skills.cmd install       instala skills + hook SessionStart"
Write-Host "  skills.cmd snapshots     lista snapshots de skills/settings"
Write-Host "  skills.cmd rollback      restaura ultimo snapshot de skills/settings"
Write-Host "  skills.cmd verify        valida manifests e skills Capybara"
Write-Host "  doctor.cmd --strict      diagnostico ponta a ponta com avisos fatais"
Write-Host "  skills.cmd sync-upstream atualiza vendor/superpowers + skills ativas"
Write-Host ""

Write-Host "## Test suite e CI" -ForegroundColor Yellow
Write-Host "  tests\run-all.cmd          roda todos os testes localmente"
Write-Host "  .github\workflows\         CI: JSON/frontmatter/secrets/encoding"
Write-Host ""

exit 0

Write-Host "Doc completa: SETUP.md  |  Overview projetos: CLAUDE.md  |  Front-page: README.md" -ForegroundColor DarkGray
Write-Host ""
