# sync.ps1 - Sincroniza memoria + chats + settings + skills + agents + commands
# de TODOS os projetos Claude (qualquer path) para backups/ do repo capybara-memory.
# Desligado neste PC (memoria.cmd desligar): nao copia, nao commita e nao envia nada.
#
# Iteracao baseada em ~/.claude/projects/ (geral, em qualquer pasta e qualquer disco).
# Source path descoberto via decoder (lib-paths.ps1). Chats via lib-chats.ps1.
#
# So apaga da copia o que este PC ja mandou e nao tem mais. A lista fica em ~/.claude/capybara-enviados.txt:
# PC novo ou formatado nao tem a lista, entao nao apaga nada.
#
# Flags:
#   --background    silencioso (pra hook)
#   --dry-run       mostra o que faria sem copiar/commit
#   --pull-first    git pull --rebase antes (DEFAULT, multi-maquina safe)
#   --no-pull       desativa o pull automatico (opt-out do default)
#   --no-chats      nao captura os .jsonl de conversa (so memoria/skills/agents)
#   --check-only    exit 1 se ha drift, 0 se sincronizado (sem mudar nada)
#
# Loga em logs/sync.log. Idempotente.

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
. "$repoRoot\lib-chats.ps1"

$claudeHome = Join-Path $env:USERPROFILE ".claude"
$claudeProjects = Join-Path $claudeHome "projects"
$claudeSettings = Join-Path $claudeHome "settings.json"
$logsDir = Join-Path $repoRoot "logs"
$logFile = Join-Path $logsDir "sync.log"
if (-not (Test-Path $logsDir)) { New-Item -ItemType Directory -Force -Path $logsDir | Out-Null }

$mode = if ($args -contains '--background') { 'BG' } else { 'FG' }
$noPull = $args -contains '--no-pull'
$pullFirst = -not $noPull
$noChats = $args -contains '--no-chats'
$checkOnly = $args -contains '--check-only'
$dryRun = ($args -contains '--dry-run') -or $checkOnly

function Write-Log($line) {
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Add-Content -Path $logFile -Value "[$ts] [$mode] $line"
}

$memRepo = Get-MemoryRepo $repoRoot
$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    if (-not $dryRun) { Write-Log "nao rodou: $bloqueio" }
    Write-Host "[sync] $bloqueio" -ForegroundColor Yellow
    if (Test-MemoriaDesligada $repoRoot) { exit 0 }
    exit 1
}

if ($mode -eq 'BG' -and $args -notcontains '--solto') {
    $argumentos = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"')) + @($args) + '--solto'
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $argumentos
    exit 0
}
if ($mode -eq 'BG') { try { [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'BelowNormal' } catch { } }

function Reset-Conflito {
    $guarda = "conflito-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    $null = & git rebase --abort 2>&1
    if (& git status --porcelain --untracked-files=no 2>$null) { $null = & git stash push -q -m $guarda 2>&1 }
    $null = & git branch $guarda 2>&1
    if ($LASTEXITCODE -ne 0) { return $null }
    $null = & git reset -q --hard origin/main 2>&1
    if ($LASTEXITCODE -ne 0) { return $null }
    return $guarda
}

function Send-Pendente {
    Push-Location $memRepo
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $null = & git rev-parse --verify --quiet HEAD 2>$null
        if ($LASTEXITCODE -ne 0) { return $true }
        $null = & git rev-parse --verify --quiet origin/main 2>$null
        if ($LASTEXITCODE -eq 0 -and "$(& git rev-list --count origin/main..HEAD 2>$null)" -notmatch '^[1-9]') { return $true }
        $pushOut = & git push origin HEAD:main 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Log "push OK"
            return $true
        }
        Write-Log "ERRO push (commit local mantido): $($pushOut -join ' | ')"
        Write-Host "[sync] Push falhou (commit local mantido):"
        $pushOut | ForEach-Object { Write-Host "  $_" }
        return $false
    } finally {
        $ErrorActionPreference = $prev
        Pop-Location
    }
}

function Test-CommitParado {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return [bool](& git -C $memRepo status --porcelain -- backups/ 2>$null) } finally { $ErrorActionPreference = $prev }
}

function Read-Enviados([string]$arquivo) {
    $script:enviadosAntes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:enviadosAgora = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:enviadosPastas = [System.Collections.Generic.List[string]]::new()
    if (-not [System.IO.File]::Exists($arquivo)) { return }
    foreach ($linha in [System.IO.File]::ReadAllLines($arquivo)) { if ($linha) { $null = $script:enviadosAntes.Add($linha) } }
}

function Save-Enviados([string]$arquivo) {
    foreach ($chave in $script:enviadosAntes) {
        $vista = $false
        foreach ($pasta in $script:enviadosPastas) {
            if ($chave.StartsWith($pasta, [StringComparison]::OrdinalIgnoreCase)) { $vista = $true; break }
        }
        if (-not $vista) { $null = $script:enviadosAgora.Add($chave) }
    }
    $linhas = [string[]]@($script:enviadosAgora)
    [Array]::Sort($linhas, [StringComparer]::Ordinal)
    [System.IO.File]::WriteAllText($arquivo, ($linhas -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
}

function Get-ChaveCopia([string]$caminho) {
    return $caminho.Substring($memRepo.Length).Trim('\', '/').Replace('\', '/')
}

function Get-FileSha256([string]$path) {
    if (-not $script:sha256) { $script:sha256 = [System.Security.Cryptography.SHA256]::Create() }
    $stream = [System.IO.File]::OpenRead($path)
    try { return [BitConverter]::ToString($script:sha256.ComputeHash($stream)) } finally { $stream.Dispose() }
}

function Test-SameFile([System.IO.FileInfo]$a, [System.IO.FileInfo]$b) {
    if ($a.Length -ne $b.Length) { return $false }
    if ($a.LastWriteTimeUtc -eq $b.LastWriteTimeUtc) { return $true }
    return (Get-FileSha256 $a.FullName) -eq (Get-FileSha256 $b.FullName)
}

function Get-SyncFiles([string]$root) {
    if ($root -match '[\[\]\*\?`]' -or -not [System.IO.Directory]::Exists($root)) {
        return @(Get-ChildItem $root -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/](\.staging|\.trash|synced)[\\/]' })
    }
    if (($root.TrimEnd('\', '/') + '\') -match '[\\/](\.staging|\.trash|synced)[\\/]') { return @() }
    $files = [System.Collections.Generic.List[System.IO.FileSystemInfo]]::new()
    $dirs = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    $dirs.Push([System.IO.DirectoryInfo]::new($root))
    while ($dirs.Count -gt 0) {
        $dir = $dirs.Pop()
        try { $itens = $dir.GetFileSystemInfos() } catch {
            foreach ($f in @(Get-ChildItem -LiteralPath $dir.FullName -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/](\.staging|\.trash|synced)[\\/]' })) { $files.Add($f) }
            continue
        }
        foreach ($i in $itens) {
            if ($i.Attributes -band [System.IO.FileAttributes]::Hidden) { continue }
            if ($i -isnot [System.IO.DirectoryInfo]) { $files.Add($i); continue }
            if (-not ($i.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -and $i.Name -ne '.staging' -and $i.Name -ne '.trash' -and $i.Name -ne 'synced') { $dirs.Push($i) }
        }
    }
    return $files.ToArray()
}

function Sync-Dir($src, $dst, [bool]$dry, [bool]$addOnly = $false, [string]$ignora = '') {
    if (-not $dry -and -not (Test-Path $dst)) { New-Item -ItemType Directory -Force -Path $dst | Out-Null }
    $changes = 0
    $pasta = "$(Get-ChaveCopia $dst)/"
    if (-not $addOnly) { $script:enviadosPastas.Add($pasta) }
    $srcFiles = @(Get-SyncFiles $src)
    foreach ($f in $srcFiles) {
        $rel = $f.FullName.Substring($src.Length).TrimStart('\','/')
        if ($ignora -and $rel -match $ignora) { continue }
        if (-not $addOnly) { $null = $script:enviadosAgora.Add($pasta + $rel.Replace('\', '/')) }
        $dstFile = [System.IO.Path]::Combine($dst, $rel)
        $needCopy = $true
        $dstInfo = [System.IO.FileInfo]::new($dstFile)
        if ($dstInfo.Exists) {
            if (Test-SameFile $f $dstInfo) { $needCopy = $false }
        }
        if ($needCopy) {
            if (-not $dry) {
                $dstParent = Split-Path $dstFile -Parent
                if (-not (Test-Path $dstParent)) { New-Item -ItemType Directory -Force -Path $dstParent | Out-Null }
                Copy-Item -Path $f.FullName -Destination $dstFile -Force
            }
            $changes++
        }
    }
    if (-not $addOnly -and (Test-Path $dst)) {
        $dstFiles = @(Get-SyncFiles $dst)
        foreach ($f in $dstFiles) {
            $rel = $f.FullName.Substring($dst.Length).TrimStart('\','/')
            if (-not $script:enviadosAntes.Contains($pasta + $rel.Replace('\', '/'))) { continue }
            $srcFile = [System.IO.Path]::Combine($src, $rel)
            if (-not ([System.IO.File]::Exists($srcFile) -or [System.IO.Directory]::Exists($srcFile))) {
                if (-not $dry) { Remove-Item $f.FullName -Force }
                $changes++
            }
        }
    }
    return $changes
}

function Sync-File($src, $dst, [bool]$dry) {
    $chave = Get-ChaveCopia $dst
    $script:enviadosPastas.Add($chave)
    if (-not (Test-Path $src)) {
        if ((Test-Path $dst) -and $script:enviadosAntes.Contains($chave)) {
            if (-not $dry) { Remove-Item $dst -Force }
            return 1
        }
        return 0
    }
    $null = $script:enviadosAgora.Add($chave)
    if (Test-Path $dst) {
        if (Test-SameFile ([System.IO.FileInfo]::new($src)) ([System.IO.FileInfo]::new($dst))) { return 0 }
    }
    if (-not $dry) {
        $dstParent = Split-Path $dst -Parent
        if (-not (Test-Path $dstParent)) { New-Item -ItemType Directory -Force -Path $dstParent | Out-Null }
        Copy-Item -Path $src -Destination $dst -Force
    }
    return 1
}

$pendente = Join-Path $logsDir 'sync.pending'
$infoTrava = Join-Path $logsDir 'sync.lock'

function Enter-Trava {
    $ok = $false
    try { $ok = $script:trava.WaitOne(0) } catch [System.Threading.AbandonedMutexException] {
        Write-Log 'trava abandonada por um sync que morreu: assumida'
        $ok = $true
    }
    if ($ok) { [System.IO.File]::WriteAllText($infoTrava, "$PID $([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())") }
    return $ok
}

function Test-TravaVelha {
    try {
        $dono, $desde = (Get-Content $infoTrava -Raw -ErrorAction Stop).Trim() -split ' '
        $minutos = ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$desde) / 60
        if ((Get-Process -Id ([int]$dono) -ErrorAction SilentlyContinue) -and $minutos -gt 30) { return "pid $dono ha $([int]$minutos) min" }
    } catch { }
    return $null
}

function Remove-LockGitVelho {
    $limite = (Get-Date).AddMinutes(-30)
    $locks = @(Get-ChildItem -LiteralPath (Join-Path $memRepo '.git') -File -Filter '*.lock' -ErrorAction SilentlyContinue | Where-Object { ($_.Name -eq 'index.lock' -or $_.Name -like 'next-index-*.lock') -and $_.LastWriteTime -lt $limite })
    foreach ($f in $locks) {
        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        if (-not (Test-Path -LiteralPath $f.FullName)) { Write-Log "lock velho do git apagado: $($f.Name) de $($f.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))" }
    }
}

if (-not $dryRun -and $args -notcontains '--passada') {
    $temTrava = $false
    try {
        $chave = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($repoRoot.ToLowerInvariant()))).Replace('-', '').Substring(0, 16)
        $script:trava = [System.Threading.Mutex]::new($false, "Local\capybara-sync-$chave")
        $temTrava = Enter-Trava
    } catch { }
    if (-not $temTrava) {
        [System.IO.File]::WriteAllText($pendente, "$PID")
        $velha = Test-TravaVelha
        if (-not $velha) {
            Write-Log 'ocupado: outro sync em andamento, nova passada marcada'
            Write-Host '[sync] Outro sync em andamento; ele faz mais uma passada no fim.'
            exit 0
        }
        Write-Log "AVISO trava velha ($velha), seguindo sem trava"
    }
    if ($temTrava) { Remove-LockGitVelho }
    $passadas = 0
    $ec = 0
    do {
        Remove-Item $pendente -Force -ErrorAction SilentlyContinue
        $global:LASTEXITCODE = 0
        try {
            & $PSCommandPath @args --passada
            $ec = $LASTEXITCODE
        } catch {
            Write-Log "ERRO: $($_.Exception.Message)"
            Write-Host "[sync] Erro: $($_.Exception.Message)" -ForegroundColor Red
            $ec = 1
        }
        $passadas++
        $repete = (Test-Path $pendente) -and $passadas -lt 3
        if ($temTrava -and -not $repete) {
            Remove-Item $infoTrava -Force -ErrorAction SilentlyContinue
            $script:trava.ReleaseMutex()
            $repete = (Test-Path $pendente) -and $passadas -lt 3 -and (Enter-Trava)
            $temTrava = $repete
        }
    } while ($repete)
    exit $ec
}

if ($pullFirst -and -not $dryRun -and -not $checkOnly) {
    Push-Location $memRepo
    try {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $pullOut = & git pull --rebase --autostash origin main 2>&1
        $ec = $LASTEXITCODE
        $guarda = $null
        $vazio = $false
        if ($ec -ne 0) {
            Write-Log "AVISO pull --rebase falhou (ec=$ec): $($pullOut -join ' | ')"
            $parado = @('rebase-merge', 'rebase-apply') | Where-Object { Test-Path -LiteralPath "$(& git rev-parse --git-path $_)" }
            if ($parado) { $guarda = Reset-Conflito }
            $ramos = & git ls-remote --heads origin 2>$null
            $vazio = $LASTEXITCODE -eq 0 -and -not $ramos
        }
        $ErrorActionPreference = $prev
        if ($ec -eq 0) {
            Write-Log "pull --rebase OK"
        } elseif ($guarda) {
            Write-Log "conflito com o GitHub: recomecei do origin/main, commits daqui guardados em $guarda"
            Write-Host "[sync] As memorias daqui e do GitHub mudaram ao mesmo tempo. Parti da versao do GitHub e copiei as daqui por cima." -ForegroundColor Yellow
            Write-Host "[sync] Os commits que so existiam aqui ficaram no ramo $guarda do capybara-memory." -ForegroundColor Yellow
        } elseif ($vazio) {
            Write-Log 'repositorio ainda vazio no GitHub'
        } else {
            Write-Host "[sync] pull --rebase falhou, continuando assim mesmo." -ForegroundColor Yellow
        }
    } finally { Pop-Location }
}

$cfg = Read-SourcesConfig $repoRoot
$chatProjects = @($cfg.chat_projects)
$updated = @()
$bpRoot = Join-Path $memRepo "backups\projects"
$listaEnviados = Join-Path $claudeHome 'capybara-enviados.txt'
Read-Enviados $listaEnviados

$encodedDirs = @(Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[A-Za-z]--' })

foreach ($ed in $encodedDirs) {
    $encoded = $ed.Name
    $srcMemory = Join-Path $ed.FullName "memory"
    $hasMemory = (Test-Path $srcMemory) -and (@(Get-ChildItem $srcMemory -File -ErrorAction SilentlyContinue)).Count -gt 0

    $info = Get-ProjectName -encoded $encoded -repoRoot $repoRoot -scanRoots $cfg.scan_roots
    $projName = $info.Name
    $srcPath = $info.SourcePath

    # Detectar se eh o proprio repo capybara
    $selfName = Split-Path $repoRoot -Leaf
    $isSelf = $false
    if ($srcPath -and (Resolve-Path $srcPath -ErrorAction SilentlyContinue).Path -eq (Resolve-Path $repoRoot).Path) { $isSelf = $true }
    if ($projName -eq $selfName) { $isSelf = $true }

    if ($hasMemory -and -not (Test-OtherMachineProject $info $bpRoot)) {
        $dstMemory = Join-Path $bpRoot "$projName\memory"
        $isNew = -not (Test-Path $dstMemory)
        $changes = Sync-Dir $srcMemory $dstMemory $dryRun $true $(if ($isSelf) { Get-PadraoConsolidada $bpRoot })
        if ($changes -gt 0) { $updated += "$projName/memory ($changes arquivos)" }
        if ($isNew -and -not $dryRun) {
            $newProjLog = Join-Path $logsDir "new-projects.log"
            $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
            Add-Content -Path $newProjLog -Value "[$ts] novo: $projName (source: $(if ($srcPath) { $srcPath } else { 'NAO RESOLVIDO' }))"
            $hostName = $env:COMPUTERNAME
            Write-Host "[sync] 🆕 NOVO PROJETO detectado: $projName" -ForegroundColor Magenta
            if (-not $srcPath) {
                Write-Host "  💡 source path nao resolvido. Pra capturar skills/agents tambem: add-project.cmd <caminho>" -ForegroundColor Yellow
            }
        } elseif ($changes -gt 0 -and -not $srcPath) {
            Write-Host ("  💡 {0}: source path nao resolvido (skills/agents nao serao sincronizadas)" -f $projName) -ForegroundColor DarkYellow
        }
    }

    # Chats .jsonl (raw, soltos na raiz do encoded dir) -> backups/projects/<proj>/chats/
    # So captura projetos listados em sources.json -> chat_projects.
    if (-not $noChats -and ($chatProjects -contains $projName)) {
        $chatChanges = Backup-ProjectChats $ed.FullName $projName $bpRoot $dryRun
        if ($chatChanges -gt 0) { $updated += "$projName/chats ($chatChanges arquivos)" }
    }

    # Pra o proprio repo: so capturamos memory + chats + SOURCE.txt. Skills/agents/commands ja sao tracked no repo, nao duplicar.
    if ($isSelf) { continue }

    # Sempre registrar SOURCE.txt em backups/projects/ (mesmo sem memoria)
    if ($srcPath) {
        $srcMetaFile = Join-Path $bpRoot "$projName\SOURCE.txt"
        $sourceChanged = $false
        if (-not (Test-Path $srcMetaFile)) {
            $sourceChanged = $true
        } else {
            $existing = (Get-Content $srcMetaFile -Raw -ErrorAction SilentlyContinue).Trim()
            if ($existing -ne $srcPath) { $sourceChanged = $true }
        }
        if ($sourceChanged) {
            if (-not $dryRun) {
                $parent = Join-Path $bpRoot $projName
                if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
                [System.IO.File]::WriteAllText($srcMetaFile, $srcPath, [System.Text.UTF8Encoding]::new($false))
            }
            $updated += "$projName/SOURCE.txt"
        }
    }

    if ($srcPath) {
        foreach ($sub in @('skills','agents','commands')) {
            $srcSub = Join-Path $srcPath ".claude\$sub"
            if (-not (Test-Path $srcSub)) { continue }
            $hasFiles = @(Get-ChildItem $srcSub -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count
            if ($hasFiles -eq 0) { continue }
            if (Test-TrackedUpstream $srcPath ".claude/$sub") { continue }
            $dstSub = Join-Path $bpRoot "$projName\$sub"
            $changes = Sync-Dir $srcSub $dstSub $dryRun
            if ($changes -gt 0) { $updated += "$projName/$sub ($changes arquivos)" }
        }
    }
}

# Globais
if (Test-Path $claudeSettings) {
    if ((Sync-File $claudeSettings (Join-Path $memRepo "backups\global\settings.json") $dryRun) -gt 0) {
        $updated += "global/settings.json"
    }
}
if ((Sync-File (Join-Path $claudeHome "CLAUDE.md") (Join-Path $memRepo "backups\global\CLAUDE.md") $dryRun) -gt 0) {
    $updated += "global/CLAUDE.md"
}
foreach ($sub in @('skills','agents','commands')) {
    $src = Join-Path $claudeHome $sub
    $dst = Join-Path $memRepo "backups\global\$sub"
    if (Test-Path $src) {
        $hasFiles = @(Get-ChildItem $src -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count
        if ($hasFiles -gt 0) {
            $changes = Sync-Dir $src $dst $dryRun
            if ($changes -gt 0) { $updated += "global/$sub ($changes arquivos)" }
        }
    } elseif (Test-Path $dst) {
        $changes = Sync-Dir $src $dst $dryRun
        if ($changes -gt 0) { $updated += "global/$sub (removido)" }
    }
}

if ($checkOnly) {
    if ($updated.Count -eq 0) {
        Write-Host "[check] OK - tudo sincronizado." -ForegroundColor Green
        exit 0
    }
    Write-Host "[check] Drift detectado:" -ForegroundColor Yellow
    foreach ($u in $updated) { Write-Host "  - $u" }
    exit 1
}

if ($dryRun) {
    if ($updated.Count -eq 0) {
        Write-Host "[dry-run] Nada novo." -ForegroundColor Green
    } else {
        Write-Host "[dry-run] Faria:" -ForegroundColor Cyan
        foreach ($u in $updated) { Write-Host "  - $u" }
    }
    exit 0
}

if (Test-Path $claudeHome) { Save-Enviados $listaEnviados }
if ($updated.Count -eq 0 -and (Test-CommitParado)) { $updated += 'mudancas de um envio que parou antes do commit' }

if ($updated.Count -eq 0) {
    if (-not (Send-Pendente)) { exit 1 }
    Write-Log "no-op"
    Write-Host "[sync] Nada novo pra sincronizar."
    exit 0
}

Write-Log "detectado: $($updated -join '; ')"
Write-Host "[sync] Atualizados:"
foreach ($u in $updated) { Write-Host "  - $u" }

Push-Location $memRepo
try {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'

    & git add -- backups/ 2>&1 | Out-Null
    $staged = & git diff --cached --name-only -- backups/ 2>&1
    if (-not $staged) {
        $ErrorActionPreference = $prev
        if (-not (Send-Pendente)) { exit 1 }
        Write-Log "no-op apos git add"
        Write-Host "[sync] Sem mudancas no git apos add."
        exit 0
    }
    $count = $updated.Count
    $bullets = ($updated | ForEach-Object { "- $_" }) -join "`n"
    $hostName = $env:COMPUTERNAME
    $msg = "sync: (memoria) [$hostName] atualiza backup de $count item(s)`n`n$bullets"

    $commitOut = & git commit -m $msg -- backups/ 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Log "ERRO commit: $($commitOut -join ' | ')"
        Write-Host "[sync] Commit falhou:"
        $commitOut | ForEach-Object { Write-Host "  $_" }
        $ErrorActionPreference = $prev
        exit 1
    }
    Write-Log "commit OK"
    $ErrorActionPreference = $prev
    if (-not (Send-Pendente)) { exit 1 }
    Write-Host "[sync] Commit + push OK."
} finally { Pop-Location }
