# doctor.ps1 - Diagnostico ponta a ponta do Capybara
#
# Uso:
#   doctor.cmd
#   doctor.cmd --ci
#   doctor.cmd --strict

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$ci = $args -contains '--ci'
$strict = $args -contains '--strict'
$skipGitClean = $args -contains '--skip-git-clean'

$errors = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]
$ok = 0

function Add-Ok($msg) {
    $script:ok++
    Write-Host "OK  $msg" -ForegroundColor Green
}

function Add-Warn($msg) {
    $script:warnings.Add($msg) | Out-Null
    Write-Host "AVISO  $msg" -ForegroundColor Yellow
}

function Add-Error($msg) {
    $script:errors.Add($msg) | Out-Null
    Write-Host "ERRO  $msg" -ForegroundColor Red
}

function Invoke-GitAqui {
    $ErrorActionPreference = 'Continue'
    Push-Location $repoRoot
    try { & git @args 2>$null } finally { Pop-Location }
}

function Test-RequiredFile($path) {
    $full = Join-Path $repoRoot $path
    if (Test-Path $full) { Add-Ok "$path presente" } else { Add-Error "$path ausente" }
}

function Read-Json($path) {
    $full = Join-Path $repoRoot $path
    try {
        return Get-Content $full -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Add-Error "$path JSON invalido"
        return $null
    }
}

function Test-JsonFile($path) {
    $obj = Read-Json $path
    if ($obj) { Add-Ok "$path JSON valido" }
    return $obj
}

function Test-Command($name) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { Add-Ok "$name disponivel" } else { Add-Warn "$name nao encontrado no PATH" }
}

function Test-Branding($paths, $label) {
    $existing = @($paths | ForEach-Object { Join-Path $repoRoot $_ } | Where-Object { Test-Path $_ })
    if ($existing.Count -eq 0) { return }
    $hits = @($existing | ForEach-Object {
        Get-ChildItem -Recurse -File -LiteralPath $_ -ErrorAction SilentlyContinue
    } | Select-String -Pattern 'github\.com/obra/capybara|github\.com/obra/superpowers|using-superpowers|Jesse Vincent|Prime Radiant' -ErrorAction SilentlyContinue)
    if ($hits.Count -gt 0) {
        Add-Error "$label contem referencias legadas ($($hits.Count))"
        $hits | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Path):$($_.LineNumber)" -ForegroundColor Red }
    } else {
        Add-Ok "$label sem branding legado"
    }
}

function Test-SkillsTree($path, $label) {
    $root = Join-Path $repoRoot $path
    if (-not (Test-Path $root)) { Add-Error "$label ausente"; return }
    $allDirs = @(Get-ChildItem -Directory -LiteralPath $root)
    $skillDirs = @($allDirs | Where-Object { $_.Name -like 'capybara-*' -and (Test-Path (Join-Path $_.FullName 'SKILL.md')) })
    $unexpected = @($allDirs | Where-Object { $_.Name -notlike 'capybara-*' })
    if ($unexpected.Count -gt 0) {
        Add-Error "$label tem diretorios inesperados: $($unexpected.Name -join ', ')"
    }
    if ($skillDirs.Count -lt 10) {
        Add-Error "$label tem poucas skills: $($skillDirs.Count)"
    } else {
        Add-Ok "$label tem $($skillDirs.Count) skills Capybara"
    }
    foreach ($skill in $skillDirs) {
        $skillFile = Join-Path $skill.FullName 'SKILL.md'
        $raw = [System.IO.File]::ReadAllText($skillFile, [System.Text.Encoding]::UTF8)
        if ($raw -notmatch "(?m)^name:\s*$([regex]::Escape($skill.Name))\s*$") {
            Add-Error "$label/$($skill.Name) com frontmatter name divergente"
        }
    }
}

function Test-HooksIsolation {
    $forbidden = @('hooks.json', 'hooks-cursor.json', 'run-hook.cmd', 'session-start')
    $found = @()
    foreach ($name in $forbidden) {
        if (Test-Path (Join-Path $repoRoot "hooks\$name")) { $found += $name }
    }
    if ($found.Count -gt 0) {
        Add-Error "hooks/ contem hooks de agente duplicados: $($found -join ', ')"
    } else {
        Add-Ok 'hooks/ reservado para git hooks'
    }
    foreach ($name in $forbidden) {
        if (-not (Test-Path (Join-Path $repoRoot "agent-hooks\$name"))) {
            Add-Error "agent-hooks/$name ausente"
        }
    }
}

function Test-GitignoreHygiene {
    $tracked = @(Invoke-GitAqui ls-files)
    if ($LASTEXITCODE -ne 0) {
        Add-Warn 'nao foi possivel auditar arquivos rastreados pelo git'
        return
    }

    $blocked = @(
        '(^|/)node_modules/',
        '(^|/)\.next/',
        '(^|/)\.nuxt/',
        '(^|/)\.output/',
        '(^|/)\.vercel/',
        '(^|/)\.turbo/',
        '(^|/)coverage/',
        '(^|/)playwright-report/',
        '(^|/)test-results/',
        '(^|/)\.cache/',
        '(^|/)tmp/',
        '(^|/)temp/',
        '(^|/)\.local/',
        '(^|/)\.capybara/',
        '(^|/)uploads/',
        '(^|/)storage/',
        '(^|/)public/uploads/',
        '(^|/)\.env($|[./])'
    )

    $bad = @()
    foreach ($file in $tracked) {
        if ($file -match '(^|/)\.env\.example$') { continue }
        foreach ($pattern in $blocked) {
            if ($file -match $pattern) {
                $bad += $file
                break
            }
        }
    }

    if ($bad.Count -gt 0) {
        Add-Error "git rastreia arquivos/pastas que deveriam ser ignorados: $($bad[0..([Math]::Min($bad.Count - 1, 9))] -join ', ')"
    } else {
        Add-Ok 'git sem arquivos gerados/secrets comuns rastreados'
    }
}

function Test-SemMemorias {
    $achados = @(Invoke-GitAqui ls-files '--' 'backups' 'memory' '*/memory/*' '*.jsonl')
    if ($achados.Count -gt 0) { Add-Error "memoria rastreada neste repo (o lugar dela e o capybara-memory): $($achados[0..([Math]::Min($achados.Count - 1, 4))] -join ', ')" }
    else { Add-Ok 'nenhuma memoria rastreada neste repo' }
}

function Test-EnvioMemorias([bool]$temHook) {
    $bloqueio = Get-MemoriaBloqueio $repoRoot
    if (Test-MemoriaDesligada $repoRoot) {
        if ($temHook) { Add-Warn 'memorias desligadas, mas o hook SessionEnd continua instalado; rode memoria.cmd desligar' }
        else { Add-Ok 'memorias desligadas neste PC, por opcao sua (memoria.cmd ligar)' }
    } elseif ($bloqueio) { Add-Warn $bloqueio }
    elseif ($temHook) { Add-Ok 'SessionEnd auto-sync instalado' }
    else { Add-Warn 'SessionEnd auto-sync nao instalado; rode memoria.cmd ligar' }
}

function Test-UserInstall {
    $claudeHome = Join-Path $env:USERPROFILE '.claude'
    $claudeSkills = Join-Path $claudeHome 'skills'
    $settingsPath = Join-Path $claudeHome 'settings.json'
    $installed = @(Get-ChildItem -Directory -LiteralPath $claudeSkills -Filter 'capybara-*' -ErrorAction SilentlyContinue)
    if ($installed.Count -ge 10) { Add-Ok "~/.claude/skills com $($installed.Count) skills Capybara" }
    else { Add-Warn "~/.claude/skills tem $($installed.Count) skills Capybara; rode skills.cmd install" }

    if (-not (Test-Path $settingsPath)) { Add-Warn '~/.claude/settings.json ausente'; return }
    try {
        $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json
        $text = $settings | ConvertTo-Json -Depth 20
        if ($text -like '*agent-hooks*run-hook.cmd*') { Add-Ok 'SessionStart Capybara instalado' }
        else { Add-Warn 'SessionStart Capybara nao instalado' }
        Test-EnvioMemorias ($text -like '*sync.cmd*--background*')
    } catch {
        Add-Error '~/.claude/settings.json invalido'
    }
}

Write-Host '==== capybara doctor ====' -ForegroundColor Cyan
Write-Host "Repo: $repoRoot"
Write-Host ""

foreach ($file in @(
    'README.md',
    'SETUP.md',
    'CLAUDE.md',
    'skills.ps1',
    'lib-command-discovery.ps1',
    'skills.cmd',
    'skills.sh',
    'doctor.ps1',
    'doctor.cmd',
    'doctor.sh',
    'permissions.ps1',
    'permissions.cmd',
    'permissions.sh',
    'memoria.ps1',
    'memoria.cmd',
    'memoria.sh',
    'commands\README.md',
    'commands\cap-start.md',
    'commands\cap-fix.md',
    'commands\cap-review.md',
    'commands\cap-finish.md',
    'commands\cap-gitignore.md',
    'agents\README.md',
    '.opencode\plugins\capybara.js',
    'agent-hooks\run-hook.cmd',
    'agent-hooks\session-start',
    'hooks\pre-commit',
    'hooks\pre-commit-ci.sh'
)) {
    Test-RequiredFile $file
}

$pkg = Test-JsonFile 'package.json'
$codex = Test-JsonFile '.codex-plugin\plugin.json'
$claude = Test-JsonFile '.claude-plugin\plugin.json'
$cursor = Test-JsonFile '.cursor-plugin\plugin.json'
$gemini = Test-JsonFile 'gemini-extension.json'
Test-JsonFile '.claude-plugin\marketplace.json' | Out-Null

$versions = @($pkg.version, $codex.version, $claude.version, $cursor.version, $gemini.version) | Where-Object { $_ }
if (($versions | Select-Object -Unique).Count -eq 1) {
    Add-Ok "versao alinhada: $($versions[0])"
} else {
    Add-Error "versoes divergentes: $($versions -join ', ')"
}

Test-SkillsTree 'skills' 'skills/'
Test-HooksIsolation
Test-Branding @('skills', 'docs', 'commands', 'agents', 'agent-hooks', '.opencode', '.claude-plugin', '.codex-plugin', '.cursor-plugin') 'arquivos ativos'
Test-GitignoreHygiene
Test-SemMemorias

if (Test-Path (Join-Path $repoRoot 'vendor\superpowers\package.json')) {
    $vendor = Read-Json 'vendor\superpowers\package.json'
    Add-Ok "vendor/superpowers presente (v$($vendor.version))"
} else {
    Add-Error 'vendor/superpowers/package.json ausente'
}

Test-Command 'git'
Test-Command 'python'
Test-Command 'node'

if (Get-Command node -ErrorAction SilentlyContinue) {
    Push-Location $repoRoot
    $antes = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $nodeOut = & node --check .opencode\plugins\capybara.js 2>&1
        if ($LASTEXITCODE -eq 0) { Add-Ok 'OpenCode plugin passa node --check' }
        else { Add-Error "OpenCode plugin com erro de sintaxe: $($nodeOut -join ' | ')" }
    } finally { $ErrorActionPreference = $antes; Pop-Location }
}

if (-not $ci) { Test-UserInstall }

if (-not $skipGitClean) {
    $dirty = Invoke-GitAqui status --porcelain
    if ($LASTEXITCODE -ne 0) { Add-Warn 'esta pasta nao veio do git clone, entao nao recebe versao nova' }
    elseif ($dirty) { Add-Warn 'working tree tem mudancas pendentes' }
    else { Add-Ok 'working tree limpo' }
}

Write-Host ""
Write-Host "Resumo: OK=$ok  Avisos=$($warnings.Count)  Erros=$($errors.Count)" -ForegroundColor Cyan
if ($warnings.Count -gt 0) {
    Write-Host "Avisos:" -ForegroundColor Yellow
    $warnings | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
}
if ($errors.Count -gt 0) {
    Write-Host "Erros:" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
if ($strict -and $warnings.Count -gt 0) { exit 1 }
exit 0
