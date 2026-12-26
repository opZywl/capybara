# sync.ps1 - Sincroniza memoria + chats + settings + skills + agents + commands
# de TODOS os projetos Claude (qualquer path) para backups/ do repo capybara-memory.
# Desligado neste PC (memoria.cmd desligar): nao copia, nao commita e nao envia nada.
#
# Iteracao baseada em ~/.claude/projects/ (geral, em qualquer pasta e qualquer disco).
# Source path descoberto via decoder (lib-paths.ps1). Chats via lib-chats.ps1.
#
# So mexe na copia no que mudou NESTE PC desde o ultimo envio. A marca de cada arquivo enviado fica em
# ~/.claude/capybara-enviados.txt. PC novo, formatado ou com a copia baixada de novo nao tem a lista: nada e apagado.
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

function Save-Enviados {
    foreach ($chave in @($enviadosAntes.Marca.Keys)) {
        $vista = $false
        foreach ($pasta in $enviadosPastas) {
            if ($chave.StartsWith($pasta, [StringComparison]::OrdinalIgnoreCase)) { $vista = $true; break }
        }
        if (-not $vista) { Set-Enviado $enviadosAgora $chave $enviadosAntes.Marca[$chave] $enviadosAntes.Estado[$chave] }
    }
    Write-Enviados $memRepo $enviadosAgora
}

function Complete-Envio {
    if (-not (Send-Pendente)) { exit 1 }
    Save-Enviados
}

function Get-ChaveCopia([string]$caminho) {
    return $caminho.Substring($memRepo.Length).Trim('\', '/').Replace('\', '/')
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

function Test-SameFile([System.IO.FileInfo]$a, [System.IO.FileInfo]$b) {
    if ($a.Length -ne $b.Length) { return $false }
    if ($a.LastWriteTimeUtc -eq $b.LastWriteTimeUtc) { return $true }
    return (Get-FileSha256 $a.FullName) -eq (Get-FileSha256 $b.FullName)
}

function Get-MarcaDaqui([System.IO.FileInfo]$f, [string]$chave) {
    $estado = Get-EstadoArquivo $f
    $marca = $enviadosAntes.Marca[$chave]
    if ($enviadosAntes.Estado[$chave] -ne $estado) { try { $marca = Get-FileSha256 $f.FullName } catch { return '' } }
    Set-Enviado $enviadosAgora $chave $marca $estado
    return $marca
}

function Copy-SeMudou([System.IO.FileInfo]$daqui, [System.IO.FileInfo]$copia, [string]$chave, [bool]$dry, [bool]$pastaExistia) {
    if ($copia.Exists) {
        if (Test-SameFile $daqui $copia) {
            if (-not $dry) { $null = Get-MarcaDaqui $daqui $chave }
            $null = $emDia.Add((Get-CopiaDaChave $chave))
            return 0
        }
        if (Test-SemMudancaAqui $memRepo $chave $daqui.FullName (Get-MarcaDaqui $daqui $chave) $enviadosAntes) {
            $null = $maisNovos.Add((Get-CopiaDaChave $chave))
            return 0
        }
    } elseif ($pastaExistia -and $enviadosAntes.Marca[$chave] -and (Get-MarcaDaqui $daqui $chave) -eq $enviadosAntes.Marca[$chave]) {
        return 0
    }
    $null = $emDia.Add((Get-CopiaDaChave $chave))
    if (-not $dry) {
        $null = Get-MarcaDaqui $daqui $chave
        $null = [System.IO.Directory]::CreateDirectory($copia.DirectoryName)
        Copy-Item -LiteralPath $daqui.FullName -Destination $copia.FullName -Force
    }
    return 1
}

function Remove-SeMandou([string]$copia, [string]$chave, [bool]$dry) {
    if (-not $enviadosAntes.Marca[$chave] -or $enviadosAntes.Marca[$chave] -ne (Get-FileSha256 $copia)) { return 0 }
    if (-not $dry) { Remove-Item -LiteralPath $copia -Force }
    return 1
}

function Sync-Dir($src, $dst, [bool]$dry, [bool]$addOnly = $false, [string]$ignora = '', [string]$viva = '') {
    $existia = -not $addOnly -or (Test-Path -LiteralPath $dst)
    if (-not $dry -and -not (Test-Path $dst)) { New-Item -ItemType Directory -Force -Path $dst | Out-Null }
    $changes = 0
    $pasta = "$viva$(Get-ChaveCopia $dst)/"
    $enviadosPastas.Add($pasta)
    foreach ($f in @(Get-SyncFiles $src)) {
        $rel = $f.FullName.Substring($src.Length).TrimStart('\','/')
        if ($ignora -and $rel -match $ignora) { continue }
        $changes += Copy-SeMudou $f ([System.IO.Path]::Combine($dst, $rel)) ($pasta + $rel.Replace('\', '/')) $dry $existia
    }
    if (-not $addOnly -and (Test-Path $dst)) {
        foreach ($f in @(Get-SyncFiles $dst)) {
            $rel = $f.FullName.Substring($dst.Length).TrimStart('\','/')
            $srcFile = [System.IO.Path]::Combine($src, $rel)
            if ([System.IO.File]::Exists($srcFile) -or [System.IO.Directory]::Exists($srcFile)) { continue }
            $changes += Remove-SeMandou $f.FullName ($pasta + $rel.Replace('\', '/')) $dry
        }
    }
    return $changes
}

function Sync-File($src, $dst, [bool]$dry) {
    $chave = Get-ChaveCopia $dst
    $enviadosPastas.Add($chave)
    if (Test-Path $src) { return Copy-SeMudou $src $dst $chave $dry (Test-Path -LiteralPath (Split-Path $dst -Parent)) }
    if (Test-Path $dst) { return Remove-SeMandou $dst $chave $dry }
    return 0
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
$enviadosAntes = Read-Enviados $memRepo
$enviadosAgora = New-Enviados
$enviadosPastas = [System.Collections.Generic.List[string]]::new()
$maisNovos = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$emDia = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

$encodedDirs = @(Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[A-Za-z]--' })

foreach ($ed in $encodedDirs) {
    $encoded = $ed.Name
    $srcMemory = Join-Path $ed.FullName "memory"
    $hasMemory = @(Get-ChildItem -LiteralPath $srcMemory -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count -gt 0

    $info = Get-ProjectName -encoded $encoded -repoRoot $repoRoot -scanRoots $cfg.scan_roots
    $projName = $info.Name
    $srcPath = $info.SourcePath

    $viva = Get-PrefixoViva $encoded

    # Detectar se eh o proprio repo capybara (este ou outro clone dele)
    $isSelf = $projName -eq (Split-Path $repoRoot -Leaf)
    if ($srcPath -and ($srcPath.TrimEnd('\') -eq $repoRoot.TrimEnd('\') -or (Test-Path -LiteralPath (Join-Path $srcPath 'capybara.cmd')))) { $isSelf = $true }

    if ($hasMemory -and -not (Test-OtherMachineProject $info $bpRoot)) {
        $dstMemory = Join-Path $bpRoot "$projName\memory"
        $isNew = -not (Test-Path $dstMemory)
        $ignora = ''
        $gerado = Test-IndiceGerado (Join-Path $srcMemory 'MEMORY.md')
        if ($isSelf -or $gerado) {
            $ignora = Get-PadraoConsolidada $bpRoot
            if ($gerado) { $ignora += '|^MEMORY\.md$' }
        }
        $changes = Sync-Dir $srcMemory $dstMemory $dryRun $true $ignora $viva
        if ($changes -gt 0) { $updated += "$projName/memory ($changes arquivos)" }
        if ($isNew -and -not $dryRun) {
            $newProjLog = Join-Path $logsDir "new-projects.log"
            $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
            Add-Content -Path $newProjLog -Value "[$ts] novo: $projName (source: $(if ($srcPath) { $srcPath } else { 'NAO RESOLVIDO' }))"
            Write-Host "[sync] Projeto novo: $projName" -ForegroundColor Magenta
            if (-not $srcPath) {
                Write-Host "  Nao achei a pasta dele, entao as skills e os agentes ficam de fora. Para incluir: add-project.cmd <caminho>" -ForegroundColor Yellow
            } elseif (($folha = Split-Path $srcPath -Leaf) -ne $projName -and (Test-Path -LiteralPath (Join-Path $bpRoot $folha)) -and -not (Find-ProjetoLocal $folha (Join-Path $bpRoot $folha) $cfg)) {
                Write-Host "  A copia $folha e de uma pasta que nao esta neste PC. Se for o mesmo projeto: add-project.cmd `"$srcPath`" --nome $folha" -ForegroundColor Yellow
            }
        } elseif ($changes -gt 0 -and -not $srcPath) {
            Write-Host "  ${projName}: nao achei a pasta dele, entao as skills e os agentes ficam de fora." -ForegroundColor DarkYellow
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

    # Registra em SOURCE.txt a pasta do projeto, se o que esta la ainda nao leva ate ela
    if ($srcPath -and (Test-Path -LiteralPath $srcPath)) {
        $pastaCopia = Join-Path $bpRoot $projName
        $srcMetaFile = Join-Path $pastaCopia 'SOURCE.txt'
        $leva = Find-ProjetoLocal $projName $pastaCopia @{ scan_roots = $cfg.scan_roots; extra_projects = @{} }
        if (-not (Test-Path -LiteralPath $srcMetaFile) -or -not $leva -or (Get-CodigoDaPasta $leva) -ne $encoded) {
            if (-not $dryRun) {
                $null = [System.IO.Directory]::CreateDirectory($pastaCopia)
                [System.IO.File]::WriteAllText($srcMetaFile, $srcPath, [System.Text.UTF8Encoding]::new($false))
            }
            $updated += "$projName/SOURCE.txt"
        }
    }

    if ($srcPath) {
        foreach ($sub in @('skills','agents','commands')) {
            $srcSub = Join-Path $srcPath ".claude\$sub"
            if (-not (Test-Path $srcSub)) { continue }
            $dstSub = Join-Path $bpRoot "$projName\$sub"
            $hasFiles = @(Get-ChildItem $srcSub -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count
            if ($hasFiles -eq 0 -and -not (Test-Path -LiteralPath $dstSub)) { continue }
            if (Test-TrackedUpstream $srcPath ".claude/$sub") { continue }
            $changes = Sync-Dir $srcSub $dstSub $dryRun $false '' $viva
            if ($changes -gt 0) { $updated += "$projName/$sub ($changes arquivos)" }
        }
    }
}

# Globais
if (Test-Path $claudeSettings) {
    if ((Sync-File $claudeSettings (Join-Path $memRepo "backups\global\settings.json") $dryRun) -gt 0) {
        $updated += "global/settings.json"
    }
    $null = $maisNovos.Remove('backups/global/settings.json')
}
if ((Sync-File (Join-Path $claudeHome "CLAUDE.md") (Join-Path $memRepo "backups\global\CLAUDE.md") $dryRun) -gt 0) {
    $updated += "global/CLAUDE.md"
}
foreach ($sub in @('skills','agents','commands')) {
    $src = Join-Path $claudeHome $sub
    $dst = Join-Path $memRepo "backups\global\$sub"
    if (Test-Path $src) {
        $hasFiles = @(Get-ChildItem $src -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1).Count
        if ($hasFiles -gt 0 -or (Test-Path $dst)) {
            $changes = Sync-Dir $src $dst $dryRun
            if ($changes -gt 0) { $updated += "global/$sub ($changes arquivos)" }
        }
    } elseif (Test-Path $dst) {
        $changes = Sync-Dir $src $dst $dryRun
        if ($changes -gt 0) { $updated += "global/$sub (removido)" }
    }
}

$maisNovos.ExceptWith($emDia)
if ($maisNovos.Count -gt 0) {
    if (-not $dryRun) { Write-Log "$($maisNovos.Count) arquivo(s) com versao mais nova, vinda de outro PC" }
    Write-Host "[sync] $($maisNovos.Count) arquivo(s) mudaram em outro PC e aqui continuam na versao antiga. Para trazer: update.cmd" -ForegroundColor Yellow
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

if ($updated.Count -eq 0 -and (Test-CommitParado)) { $updated += 'mudancas de um envio que parou antes do commit' }

if ($updated.Count -eq 0) {
    Complete-Envio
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

    $addOut = & git add -- backups/ 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Log "ERRO git add: $($addOut -join ' | ')"
        Write-Host "[sync] O git add falhou, nada foi enviado:"
        $addOut | ForEach-Object { Write-Host "  $_" }
        exit 1
    }
    $staged = & git diff --cached --name-only -- backups/ 2>&1
    if (-not $staged) {
        $ErrorActionPreference = $prev
        Complete-Envio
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
    Complete-Envio
    Write-Host "[sync] Commit + push OK."
} finally { Pop-Location }
