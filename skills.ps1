# skills.ps1 - Gerencia a biblioteca de skills Capybara
#
# Subcomandos:
#   status                 mostra estado local e instalacao em ~/.claude/skills
#   list                   lista skills ativas do Capybara
#   install                instala skills + hook SessionStart do Capybara
#   install --no-session-start
#   uninstall              remove skills e hook SessionStart do Capybara
#   snapshots              lista snapshots de skills/settings
#   rollback [latest|path] restaura ultimo snapshot criado pelo install
#   verify                 valida manifests, skills e espelho vendorizado
#   sync-upstream [--source <path>]

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }

$commandDiscoveryScript = Join-Path $repoRoot 'lib-command-discovery.ps1'
if (Test-Path $commandDiscoveryScript) { . $commandDiscoveryScript }
. "$repoRoot\lib-paths.ps1"

$skillsRoot = Join-Path $repoRoot 'skills'
$vendorRoot = Join-Path $repoRoot 'vendor\superpowers'
$userHome = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { [Environment]::GetFolderPath('UserProfile') }
$claudeHome = Join-Path $userHome '.claude'
$claudeSkills = Join-Path $claudeHome 'skills'
$claudeAgents = Join-Path $claudeHome 'agents'
$claudeCommands = Join-Path $claudeHome 'commands'
$capybaraAgents = Join-Path $repoRoot 'agents'
$capybaraCommands = Join-Path $repoRoot 'commands'
$snapshotRoot = Join-Path $claudeHome 'capybara-skill-snapshots'
$settingsPath = Join-Path $claudeHome 'settings.json'
$sessionHook = Join-Path $repoRoot 'agent-hooks\run-hook.cmd'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

function Write-Ok($msg) { Write-Host "OK  $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "AVISO  $msg" -ForegroundColor Yellow }
function Write-Bad($msg) { Write-Host "ERRO  $msg" -ForegroundColor Red }

function Get-CapybaraSkillDirs {
    if (-not (Test-Path $skillsRoot)) { return @() }
    return @(Get-ChildItem -Directory -LiteralPath $skillsRoot -Filter 'capybara-*' |
        Where-Object { Test-Path (Join-Path $_.FullName 'SKILL.md') } |
        Sort-Object Name)
}

function Get-FrontmatterName($skillFile) {
    $content = [System.IO.File]::ReadAllText($skillFile, [System.Text.Encoding]::UTF8)
    if ($content -match '(?m)^name:\s*([A-Za-z0-9_-]+)\s*$') { return $Matches[1] }
    return $null
}

function Get-FrontmatterDescription($skillFile) {
    $content = [System.IO.File]::ReadAllText($skillFile, [System.Text.Encoding]::UTF8)
    if ($content -match '(?m)^description:\s*"?([^"\r\n]+)"?\s*$') { return $Matches[1] }
    return ''
}

function Read-JsonFile($path) {
    if (-not (Test-Path $path)) { return [PSCustomObject]@{} }
    return Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Save-JsonFile($path, $obj) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $json = $obj | ConvertTo-Json -Depth 30
    [System.IO.File]::WriteAllText($path, $json + [Environment]::NewLine, $utf8NoBom)
}

function Copy-DirectoryClean($src, $dst) {
    if (-not (Test-Path $src)) { throw "source not found: $src" }
    if (Test-Path $dst) {
        $dstFull = (Resolve-Path $dst).Path
        $parentFull = (Resolve-Path (Split-Path $dst -Parent)).Path
        if (-not ($dstFull.StartsWith($parentFull, [StringComparison]::OrdinalIgnoreCase))) {
            throw "refusing to remove unexpected path: $dstFull"
        }
        Remove-Item -LiteralPath $dst -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    Copy-Item -LiteralPath (Join-Path $src '*') -Destination $dst -Recurse -Force
}

function Copy-FilteredTree($from, $to) {
    $excludeDirs = @('.git', '.idea', 'node_modules', '.worktrees', '.private-journal', '.claude', 'triage', 'inspo')
    $excludeFiles = @('.DS_Store')
    if (-not (Test-Path $to)) { New-Item -ItemType Directory -Force -Path $to | Out-Null }
    foreach ($item in Get-ChildItem -Force -LiteralPath $from) {
        if ($item.PSIsContainer) {
            if ($excludeDirs -contains $item.Name) { continue }
            Copy-FilteredTree $item.FullName (Join-Path $to $item.Name)
        } else {
            if ($excludeFiles -contains $item.Name) { continue }
            Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $to $item.Name) -Force
        }
    }
}

function Convert-CapybaraText($text) {
    $text = $text -creplace '(?m)^name:\s*([A-Za-z0-9_-]+)\s*$', 'name: capybara-$1'
    $text = $text -creplace 'superpowers:([A-Za-z0-9_-]+)', 'capybara-$1'
    $text = $text -creplace 'SUPERPOWERS', 'CAPYBARA'
    $text = $text -creplace 'Superpowers', 'Capybara'
    $text = $text -creplace 'superpowers', 'capybara'
    $text = $text -creplace 'github\.com/obra/capybara', 'github.com/opZywl/capybara'
    $text = $text -creplace '\.superpowers/', '.capybara/'
    $text = $text -creplace '\.SUPERPOWERS/', '.CAPYBARA/'
    return $text
}

function Copy-AdaptedSkillTree($from, $to) {
    $textExt = @('.md', '.js', '.cjs', '.mjs', '.ts', '.html', '.dot', '.sh', '.json', '.txt')
    if (-not (Test-Path $to)) { New-Item -ItemType Directory -Force -Path $to | Out-Null }
    foreach ($item in Get-ChildItem -Force -LiteralPath $from) {
        $target = Join-Path $to $item.Name
        if ($item.PSIsContainer) {
            Copy-AdaptedSkillTree $item.FullName $target
        } elseif ($textExt -contains $item.Extension) {
            $raw = [System.IO.File]::ReadAllText($item.FullName, [System.Text.Encoding]::UTF8)
            [System.IO.File]::WriteAllText($target, (Convert-CapybaraText $raw), $utf8NoBom)
        } else {
            Copy-Item -LiteralPath $item.FullName -Destination $target -Force
        }
    }
}

function Clear-DirectoryChildren($path, $expectedParent) {
    if (-not (Test-Path $path)) { New-Item -ItemType Directory -Force -Path $path | Out-Null; return }
    $pathFull = (Resolve-Path $path).Path
    $parentFull = (Resolve-Path $expectedParent).Path
    if (-not ($pathFull.StartsWith($parentFull, [StringComparison]::OrdinalIgnoreCase))) {
        throw "refusing to clear path outside expected parent: $pathFull"
    }
    Get-ChildItem -Force -LiteralPath $path | Remove-Item -Recurse -Force
}

function Assert-ChildPath($path, $expectedParent, $label) {
    $parentFull = (Resolve-Path $expectedParent).Path
    if (Test-Path $path) {
        $pathFull = (Resolve-Path $path).Path
    } else {
        $pathFull = [System.IO.Path]::GetFullPath($path)
    }
    if (-not $pathFull.StartsWith($parentFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "refusing to modify unexpected $label path: $pathFull"
    }
}

function Get-ManagedSkillNames {
    return @(
        'brainstorming',
        'dispatching-parallel-agents',
        'executing-plans',
        'finishing-a-development-branch',
        'receiving-code-review',
        'requesting-code-review',
        'subagent-driven-development',
        'systematic-debugging',
        'test-driven-development',
        'using-capybara',
        'using-git-worktrees',
        'verification-before-completion',
        'writing-plans',
        'writing-skills'
    ) + @((Get-CapybaraSkillDirs | Select-Object -ExpandProperty Name))
}

function New-CapybaraSkillsSnapshot($reason) {
    if (-not (Test-Path $snapshotRoot)) { New-Item -ItemType Directory -Force -Path $snapshotRoot | Out-Null }
    Assert-ChildPath $snapshotRoot $claudeHome 'snapshot root'

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $snapshot = Join-Path $snapshotRoot $stamp
    New-Item -ItemType Directory -Force -Path $snapshot | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $snapshot 'skills') | Out-Null

    $copied = 0
    if (Test-Path $claudeSkills) {
        foreach ($name in Get-ManagedSkillNames) {
            $src = Join-Path $claudeSkills $name
            if (-not (Test-Path $src)) { continue }
            Copy-Item -LiteralPath $src -Destination (Join-Path $snapshot 'skills') -Recurse -Force
            $copied++
        }
    }
    if (Test-Path $settingsPath) {
        Copy-Item -LiteralPath $settingsPath -Destination (Join-Path $snapshot 'settings.json') -Force
    }

    $meta = [PSCustomObject]@{
        created_at = (Get-Date).ToString('s')
        reason = $reason
        copied_skill_dirs = $copied
        repo = $repoRoot
    }
    Save-JsonFile (Join-Path $snapshot 'snapshot.json') $meta
    Remove-OldSnapshots 10
    Write-Ok "snapshot criado: $snapshot"
    return $snapshot
}

function Remove-OldSnapshots($keep) {
    if (-not (Test-Path $snapshotRoot)) { return }
    $snapshots = @(Get-ChildItem -Directory -LiteralPath $snapshotRoot | Sort-Object Name -Descending)
    if ($snapshots.Count -le $keep) { return }
    foreach ($snapshot in @($snapshots | Select-Object -Skip $keep)) {
        Assert-ChildPath $snapshot.FullName $snapshotRoot 'snapshot'
        Remove-Item -LiteralPath $snapshot.FullName -Recurse -Force
    }
}

function Get-LatestSnapshot {
    if (-not (Test-Path $snapshotRoot)) { return $null }
    return @(Get-ChildItem -Directory -LiteralPath $snapshotRoot | Sort-Object Name -Descending | Select-Object -First 1)[0]
}

function Show-Snapshots {
    if (-not (Test-Path $snapshotRoot)) {
        Write-Host 'Nenhum snapshot de skills ainda.'
        return
    }
    $snapshots = @(Get-ChildItem -Directory -LiteralPath $snapshotRoot | Sort-Object Name -Descending)
    if ($snapshots.Count -eq 0) {
        Write-Host 'Nenhum snapshot de skills ainda.'
        return
    }
    foreach ($snapshot in $snapshots) {
        $metaPath = Join-Path $snapshot.FullName 'snapshot.json'
        $reason = ''
        if (Test-Path $metaPath) {
            try { $reason = (Read-JsonFile $metaPath).reason } catch {}
        }
        Write-Host ("  {0,-18} {1}" -f $snapshot.Name, $reason)
    }
}

function Restore-CapybaraSkillsSnapshot($target) {
    if (-not $target -or $target -eq 'latest') {
        $latest = Get-LatestSnapshot
        if (-not $latest) { Write-Bad 'nenhum snapshot encontrado'; exit 1 }
        $target = $latest.FullName
    }
    if (-not (Test-Path $target)) {
        $candidate = Join-Path $snapshotRoot $target
        if (Test-Path $candidate) { $target = $candidate }
    }
    if (-not (Test-Path $target)) { Write-Bad "snapshot nao encontrado: $target"; exit 1 }

    $snapshot = (Resolve-Path $target).Path
    Assert-ChildPath $snapshot $snapshotRoot 'snapshot'
    $snapshotSkills = Join-Path $snapshot 'skills'
    if (-not (Test-Path $snapshotSkills)) { Write-Bad "snapshot sem pasta skills: $snapshot"; exit 1 }

    $null = New-CapybaraSkillsSnapshot 'pre-rollback'

    if (-not (Test-Path $claudeSkills)) { New-Item -ItemType Directory -Force -Path $claudeSkills | Out-Null }
    foreach ($name in Get-ManagedSkillNames) {
        $dst = Join-Path $claudeSkills $name
        if (Test-Path $dst) {
            Assert-ChildPath $dst $claudeSkills 'skill'
            Remove-Item -LiteralPath $dst -Recurse -Force
        }
    }
    foreach ($skill in Get-ChildItem -Directory -LiteralPath $snapshotSkills) {
        Copy-Item -LiteralPath $skill.FullName -Destination (Join-Path $claudeSkills $skill.Name) -Recurse -Force
    }
    $snapshotSettings = Join-Path $snapshot 'settings.json'
    if (Test-Path $snapshotSettings) {
        Copy-Item -LiteralPath $snapshotSettings -Destination $settingsPath -Force
    }
    Write-Ok "snapshot restaurado: $snapshot"
}

function Invoke-SyncUpstream($sourcePath) {
    if (-not $sourcePath) {
        $candidates = @((Join-Path (Split-Path $repoRoot -Parent) 'superpowers'))
        foreach ($candidate in $candidates) {
            if (Test-Path (Join-Path $candidate 'skills')) { $sourcePath = $candidate; break }
        }
    }
    if (-not $sourcePath -or -not (Test-Path (Join-Path $sourcePath 'skills'))) {
        Write-Bad 'source do upstream nao encontrado. Use: skills.cmd sync-upstream --source <path>'
        exit 1
    }

    $sourcePath = (Resolve-Path $sourcePath).Path
    New-Item -ItemType Directory -Force -Path (Split-Path $vendorRoot -Parent) | Out-Null
    Clear-DirectoryChildren $vendorRoot (Join-Path $repoRoot 'vendor')
    Copy-FilteredTree $sourcePath $vendorRoot

    Clear-DirectoryChildren $skillsRoot $repoRoot
    $sourceSkills = Join-Path $vendorRoot 'skills'
    foreach ($dir in Get-ChildItem -Directory -LiteralPath $sourceSkills) {
        $base = $dir.Name -creplace 'superpowers', 'capybara'
        Copy-AdaptedSkillTree $dir.FullName (Join-Path $skillsRoot "capybara-$base")
    }

    Write-Ok "upstream sincronizado de $sourcePath"
    Write-Ok "skills ativas geradas: $((Get-CapybaraSkillDirs).Count)"
}

function Entry-HasCommand($entry, $needle) {
    if ($entry -and $entry.command -and ($entry.command -like "*$needle*")) { return $true }
    if ($entry -and $entry.hooks) {
        foreach ($h in @($entry.hooks)) {
            if ($h.command -and ($h.command -like "*$needle*")) { return $true }
        }
    }
    return $false
}

function Install-SessionStartHook {
    if (-not (Test-Path $sessionHook)) {
        Write-Warn 'agent-hooks/run-hook.cmd nao encontrado; pulando SessionStart'
        return
    }

    $settings = Read-JsonFile $settingsPath
    if (-not ($settings.PSObject.Properties.Name -contains 'hooks')) {
        $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $hooks = $settings.hooks
    $cmdLine = Get-ComandoHook $sessionHook 'session-start'
    $newEntry = [PSCustomObject]@{
        matcher = 'startup|clear|compact'
        hooks = @([PSCustomObject]@{
            type = 'command'
            command = $cmdLine
            async = $false
            timeout = 15
        })
    }

    if ($hooks.PSObject.Properties.Name -contains 'SessionStart') {
        $existing = @($hooks.SessionStart)
        $filtered = @($existing | Where-Object { -not (Entry-HasCommand $_ 'agent-hooks*run-hook.cmd') })
        $hooks.SessionStart = @($filtered) + @($newEntry)
    } else {
        $hooks | Add-Member -NotePropertyName 'SessionStart' -NotePropertyValue @($newEntry) -Force
    }

    if (Test-Path $settingsPath) {
        Copy-Item $settingsPath "$settingsPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force
    }
    Save-JsonFile $settingsPath $settings
    Write-Ok 'hook SessionStart do Capybara instalado'
}

function Remove-SessionStartHook {
    if (-not (Test-Path $settingsPath)) { return }
    $settings = Read-JsonFile $settingsPath
    if (-not ($settings.PSObject.Properties.Name -contains 'hooks')) { return }
    $hooks = $settings.hooks
    if (-not ($hooks.PSObject.Properties.Name -contains 'SessionStart')) { return }
    $filtered = @(@($hooks.SessionStart) | Where-Object { -not (Entry-HasCommand $_ 'agent-hooks*run-hook.cmd') })
    $hooks.SessionStart = $filtered
    Copy-Item $settingsPath "$settingsPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force
    Save-JsonFile $settingsPath $settings
    Write-Ok 'hook SessionStart do Capybara removido'
}

function Install-CapybaraSkills($installSessionStart) {
    $skillDirs = Get-CapybaraSkillDirs
    if ($skillDirs.Count -eq 0) { Write-Bad 'nenhuma skill Capybara encontrada em skills/'; exit 1 }
    if (-not (Test-Path $claudeSkills)) { New-Item -ItemType Directory -Force -Path $claudeSkills | Out-Null }

    $null = New-CapybaraSkillsSnapshot 'pre-install'
    Remove-LegacyUpstreamSkills

    foreach ($skill in $skillDirs) {
        $dst = Join-Path $claudeSkills $skill.Name
        if (Test-Path $dst) {
            $parent = (Resolve-Path (Split-Path $dst -Parent)).Path
            if ($parent -ne (Resolve-Path $claudeSkills).Path -or $skill.Name -notlike 'capybara-*') {
                throw "refusing to replace unexpected skill path: $dst"
            }
            Remove-Item -LiteralPath $dst -Recurse -Force
        }
        Copy-Item -LiteralPath $skill.FullName -Destination $dst -Recurse -Force
    }

    Write-Ok "skills instaladas em $claudeSkills ($($skillDirs.Count))"

    # Instala agents globalmente (apenas os do capybara, com prefixo seguro)
    if (Test-Path $capybaraAgents) {
        if (-not (Test-Path $claudeAgents)) { New-Item -ItemType Directory -Force -Path $claudeAgents | Out-Null }
        $agentFiles = @(Get-ChildItem -LiteralPath $capybaraAgents -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'README.md' })
        foreach ($af in $agentFiles) {
            $dstName = "capybara-$($af.BaseName).md"
            $dst = Join-Path $claudeAgents $dstName
            Copy-Item -LiteralPath $af.FullName -Destination $dst -Force
        }
        if ($agentFiles.Count -gt 0) { Write-Ok "agents instalados em $claudeAgents ($($agentFiles.Count), prefixo capybara-)" }
    }

    # Instala commands globalmente
    if (Test-Path $capybaraCommands) {
        if (-not (Test-Path $claudeCommands)) { New-Item -ItemType Directory -Force -Path $claudeCommands | Out-Null }
        $cmdFiles = @(Get-ChildItem -LiteralPath $capybaraCommands -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'README.md' })
        foreach ($cf in $cmdFiles) {
            $dst = Join-Path $claudeCommands $cf.Name
            Copy-Item -LiteralPath $cf.FullName -Destination $dst -Force
        }
        if ($cmdFiles.Count -gt 0) { Write-Ok "commands instalados em $claudeCommands ($($cmdFiles.Count))" }
    }

    if (Get-Command Install-CapybaraCommandDiscovery -ErrorAction SilentlyContinue) {
        $discovery = Install-CapybaraCommandDiscovery -RepoRoot $repoRoot
        Write-Ok "comandos globais Capybara prontos ($($discovery.CommandCount) launchers; shims: $($discovery.ShimWritten); PATH: $($discovery.UserPathReason))"
        foreach ($warning in @($discovery.Warnings)) { Write-Warn $warning }
    }

    if ($installSessionStart) { Install-SessionStartHook }
}

function Remove-LegacyUpstreamSkills {
    if (-not (Test-Path $claudeSkills)) { return }
    $legacyNames = @(Get-ManagedSkillNames | Where-Object { $_ -notlike 'capybara-*' })
    $removed = 0
    foreach ($name in $legacyNames) {
        $dir = Join-Path $claudeSkills $name
        $skillFile = Join-Path $dir 'SKILL.md'
        if (-not (Test-Path $skillFile)) { continue }
        $raw = [System.IO.File]::ReadAllText($skillFile, [System.Text.Encoding]::UTF8)
        $frontmatterName = if ($raw -match '(?m)^name:\s*([A-Za-z0-9_-]+)\s*$') { $Matches[1] } else { '' }
        if ($frontmatterName -eq $name -or $raw -match 'Superpowers|superpowers|using-superpowers') {
            Remove-Item -LiteralPath $dir -Recurse -Force
            $removed++
        }
    }
    if ($removed -gt 0) { Write-Ok "skills legadas removidas ($removed)" }
}

function Uninstall-CapybaraSkills {
    if (Test-Path $claudeSkills) {
        foreach ($skill in Get-ChildItem -Directory -LiteralPath $claudeSkills -Filter 'capybara-*' -ErrorAction SilentlyContinue) {
            Remove-Item -LiteralPath $skill.FullName -Recurse -Force
        }
        Write-Ok 'skills Capybara removidas de ~/.claude/skills'
    }
    if (Test-Path $claudeAgents) {
        foreach ($af in Get-ChildItem -File -LiteralPath $claudeAgents -Filter 'capybara-*.md' -ErrorAction SilentlyContinue) {
            Remove-Item -LiteralPath $af.FullName -Force
        }
        Write-Ok 'agents Capybara removidos de ~/.claude/agents'
    }
    if ((Test-Path $claudeCommands) -and (Test-Path $capybaraCommands)) {
        $names = @(Get-ChildItem -LiteralPath $capybaraCommands -File -Filter '*.md' | ForEach-Object { $_.Name })
        foreach ($n in $names) {
            $p = Join-Path $claudeCommands $n
            if (Test-Path $p) { Remove-Item -LiteralPath $p -Force }
        }
        Write-Ok 'commands Capybara removidos de ~/.claude/commands'
    }
    if (Get-Command Uninstall-CapybaraCommandShims -ErrorAction SilentlyContinue) {
        $removed = Uninstall-CapybaraCommandShims -RepoRoot $repoRoot
        Write-Ok "shims globais Capybara removidos ($($removed.Removed))"
    }
    Remove-SessionStartHook
}

function Test-SessionStartInstalled {
    if (-not (Test-Path $settingsPath)) { return $false }
    try {
        $settings = Read-JsonFile $settingsPath
        if (-not $settings.hooks -or -not $settings.hooks.SessionStart) { return $false }
        foreach ($entry in @($settings.hooks.SessionStart)) {
            if (Entry-HasCommand $entry 'agent-hooks*run-hook.cmd') { return $true }
        }
    } catch {
        return $false
    }
    return $false
}

function Show-List {
    foreach ($skill in Get-CapybaraSkillDirs) {
        $file = Join-Path $skill.FullName 'SKILL.md'
        $name = Get-FrontmatterName $file
        $desc = Get-FrontmatterDescription $file
        Write-Host ("  {0,-42} {1}" -f $name, $desc)
    }
}

function Show-Status {
    $active = Get-CapybaraSkillDirs
    $installed = @()
    if (Test-Path $claudeSkills) {
        $installed = @(Get-ChildItem -Directory -LiteralPath $claudeSkills -Filter 'capybara-*' -ErrorAction SilentlyContinue)
    }
    $version = '(sem package.json)'
    $pkg = Join-Path $vendorRoot 'package.json'
    if (Test-Path $pkg) {
        try { $version = (Read-JsonFile $pkg).version } catch { $version = '(package invalido)' }
    }

    $activeAgents = if (Test-Path $capybaraAgents) { @(Get-ChildItem -LiteralPath $capybaraAgents -File -Filter '*.md' | Where-Object { $_.Name -ne 'README.md' }).Count } else { 0 }
    $installedAgents = if (Test-Path $claudeAgents) { @(Get-ChildItem -LiteralPath $claudeAgents -File -Filter 'capybara-*.md' -ErrorAction SilentlyContinue).Count } else { 0 }
    $activeCommands = if (Test-Path $capybaraCommands) { @(Get-ChildItem -LiteralPath $capybaraCommands -File -Filter '*.md' | Where-Object { $_.Name -ne 'README.md' }).Count } else { 0 }
    $installedCommands = 0
    if ((Test-Path $claudeCommands) -and (Test-Path $capybaraCommands)) {
        foreach ($n in (Get-ChildItem -LiteralPath $capybaraCommands -File -Filter '*.md' | Where-Object { $_.Name -ne 'README.md' } | ForEach-Object { $_.Name })) {
            if (Test-Path (Join-Path $claudeCommands $n)) { $installedCommands++ }
        }
    }

    Write-Host '==== capybara skills status ====' -ForegroundColor Cyan
    Write-Host "Repo: $repoRoot"
    Write-Host "Skills ativas: $($active.Count)"
    Write-Host "Instaladas em ~/.claude/skills: $($installed.Count)"
    Write-Host "Agents ativos: $activeAgents"
    Write-Host "Instalados em ~/.claude/agents: $installedAgents (com prefixo capybara-)"
    Write-Host "Commands ativos: $activeCommands"
    Write-Host "Instalados em ~/.claude/commands: $installedCommands"
    Write-Host "SessionStart: $(if (Test-SessionStartInstalled) { 'instalado' } else { 'nao instalado' })"
    $vendorStatus = if (Test-Path $vendorRoot) { ('presente (v{0})' -f $version) } else { 'ausente' }
    Write-Host "Vendor upstream: $vendorStatus"
    Write-Host "Codex plugin: $(if (Test-Path (Join-Path $repoRoot '.codex-plugin\plugin.json')) { 'presente' } else { 'ausente' })"
}

function Invoke-Verify {
    $errors = @()
    $skillDirs = Get-CapybaraSkillDirs
    $unexpectedSkillDirs = @()
    if (Test-Path $skillsRoot) {
        $unexpectedSkillDirs = @(Get-ChildItem -Directory -LiteralPath $skillsRoot | Where-Object { $_.Name -notlike 'capybara-*' })
    }
    foreach ($dir in $unexpectedSkillDirs) {
        $errors += "diretorio inesperado em skills/: $($dir.Name)"
    }
    if ($skillDirs.Count -lt 10) { $errors += "poucas skills ativas: $($skillDirs.Count)" }
    foreach ($skill in $skillDirs) {
        $file = Join-Path $skill.FullName 'SKILL.md'
        $name = Get-FrontmatterName $file
        if ($name -ne $skill.Name) { $errors += "$($skill.Name): frontmatter name '$name' nao bate com pasta" }
    }

    foreach ($jsonPath in @(
        '.codex-plugin\plugin.json',
        '.claude-plugin\plugin.json',
        '.cursor-plugin\plugin.json',
        'gemini-extension.json',
        'package.json'
    )) {
        $full = Join-Path $repoRoot $jsonPath
        if (-not (Test-Path $full)) { $errors += "manifest ausente: $jsonPath"; continue }
        try { Get-Content $full -Raw -Encoding UTF8 | ConvertFrom-Json | Out-Null } catch { $errors += "JSON invalido: $jsonPath" }
    }

    foreach ($needed in @('agent-hooks\session-start', 'agent-hooks\run-hook.cmd', 'agent-hooks\hooks.json', 'agent-hooks\hooks-cursor.json')) {
        if (-not (Test-Path (Join-Path $repoRoot $needed))) { $errors += "arquivo ausente: $needed" }
    }
    if (-not (Test-Path (Join-Path $vendorRoot 'skills'))) { $errors += 'vendor/superpowers/skills ausente' }

    $brandFiles = @(Get-ChildItem -Recurse -File -LiteralPath $skillsRoot -ErrorAction SilentlyContinue)
    $brandHits = @($brandFiles | Select-String -Pattern 'Superpowers|superpowers|obra/superpowers|Jesse Vincent|Prime Radiant' -ErrorAction SilentlyContinue)
    if ($brandHits.Count -gt 0) { $errors += "branding upstream apareceu nas skills ativas ($($brandHits.Count) ocorrencias)" }

    if ($errors.Count -gt 0) {
        Write-Bad 'verificacao falhou'
        foreach ($e in $errors) { Write-Host "  - $e" }
        exit 1
    }
    Write-Ok "verificacao passou ($($skillDirs.Count) skills)"
}

$command = if ($args.Count -gt 0) { $args[0] } else { 'status' }
$rest = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }

switch ($command) {
    'status' { Show-Status }
    'list' { Show-List }
    'install' { Install-CapybaraSkills (-not ($rest -contains '--no-session-start')) }
    'uninstall' { Uninstall-CapybaraSkills }
    'snapshots' { Show-Snapshots }
    'rollback' {
        $target = if ($rest.Count -gt 0) { $rest[0] } else { 'latest' }
        Restore-CapybaraSkillsSnapshot $target
    }
    'verify' { Invoke-Verify }
    'sync-upstream' {
        $source = $null
        for ($i = 0; $i -lt $rest.Count; $i++) {
            if ($rest[$i] -eq '--source' -and $i + 1 -lt $rest.Count) { $source = $rest[$i + 1]; $i++ }
            elseif (-not $source -and $rest[$i] -notlike '--*') { $source = $rest[$i] }
        }
        Invoke-SyncUpstream $source
    }
    default {
        Write-Host 'Uso: skills.cmd [status|list|install|uninstall|snapshots|rollback|verify|sync-upstream]'
        exit 2
    }
}
