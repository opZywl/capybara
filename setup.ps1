# setup.ps1 - Instala o capybara nesta maquina depois do clone.
#
# O que faz:
#   1. Cria sources.json default se nao existir
#   2. Com o capybara-memory ao lado e ligado (memoria.cmd ligar), restaura as memorias:
#      - ~/.claude/projects/<encoded>/memory/ deste repo, com as de todos os projetos
#        (prefixadas <projeto>__) + MEMORY.md consolidado
#      - ~/.claude/{skills,agents,commands,CLAUDE.md} globais
#      - memoria, chats .jsonl e .claude/{skills,agents,commands} de cada projeto local
#      O que este PC tinha de diferente vai antes pra ~/.claude/capybara-antes/<data>/
#   3. Instala skills Capybara e hook SessionStart
#   4. Instala a descoberta global dos comandos
#   5. Ativa o pre-commit hook (git config core.hooksPath hooks)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
. "$repoRoot\lib-chats.ps1"
$commandDiscoveryScript = Join-Path $repoRoot "lib-command-discovery.ps1"
if (Test-Path $commandDiscoveryScript) { . $commandDiscoveryScript }

$absPath = (Resolve-Path $repoRoot).Path.TrimEnd('\')
$encoded = Get-EncodedName $absPath
Write-Host "Repo detectado: $absPath" -ForegroundColor Cyan
Write-Host "Pasta codificada do Claude: $encoded" -ForegroundColor Cyan

$claudeHome = Join-Path $env:USERPROFILE ".claude"
# sources.json default
$srcCfg = Join-Path $repoRoot "sources.json"
if (-not (Test-Path $srcCfg)) {
    $defaultRoot = Split-Path $absPath -Parent
    $defObj = [PSCustomObject]@{
        scan_roots = @($defaultRoot)
        extra_projects = [PSCustomObject]@{}
    }
    Write-SourcesJson $repoRoot $defObj
    Write-Host "Criado sources.json com scan_root default: $defaultRoot" -ForegroundColor Green
}

$memRepo = Get-MemoryRepo $repoRoot
$enviados = $null
$guarda = Join-Path $claudeHome "capybara-antes\$(Get-Date -Format 'yyyyMMdd-HHmmss')"
$guardados = 0
$soDaqui = 0

function Save-Antes([string]$arquivo, [string]$nome) {
    $copia = Join-Path $guarda $nome
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($copia))
    Copy-Item -LiteralPath $arquivo -Destination $copia -Force
    $script:guardados++
}

function Restore-Arquivo([string]$src, [string]$dst, [string]$nome, [string]$chave) {
    $marca = Get-FileSha256 $src
    if (Test-Path -LiteralPath $dst) {
        $daqui = Get-FileSha256 $dst
        if ($daqui -eq $marca) { Set-Enviado $enviados $chave $marca (Get-EstadoArquivo $dst); return 0 }
        if ($enviados.Marca[$chave] -eq $marca) { $script:soDaqui++; return 0 }
        if (-not (Test-SemMudancaAqui $memRepo $chave $dst $daqui $enviados)) {
            if (-not $nome) { return 0 }
            Save-Antes $dst $nome
        }
    }
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($dst))
    Copy-Item -LiteralPath $src -Destination $dst -Force
    Set-Enviado $enviados $chave $marca (Get-EstadoArquivo $dst)
    return 1
}

function Restore-Pasta([string]$src, [string]$dst, [string]$nome, [string]$chave) {
    $base = (Get-Item -LiteralPath $src).FullName.TrimEnd('\')
    $trazidos = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $base -Recurse -File)) {
        $rel = $f.FullName.Substring($base.Length + 1)
        $trazidos += Restore-Arquivo $f.FullName (Join-Path $dst $rel) "$nome\$rel" "$chave/$($rel.Replace('\', '/'))"
    }
    return $trazidos
}

function Restore-Memorias {
    $script:enviados = Read-Enviados $memRepo
    $targetMemory = Join-Path $claudeHome "projects\$encoded\memory"
    if (-not (Test-Path $targetMemory)) {
        New-Item -ItemType Directory -Force -Path $targetMemory | Out-Null
        Write-Host "Criado: $targetMemory" -ForegroundColor Green
    } else {
        Write-Host "Ja existia: $targetMemory" -ForegroundColor Yellow
    }

    # Restore memoria do backup
    $copied = 0
    $skipped = 0
    $bpRoot = Join-Path $memRepo "backups\projects"
    $consolidada = Get-PadraoConsolidada $bpRoot
    $projects = Get-ChildItem $bpRoot -Directory -ErrorAction SilentlyContinue
    foreach ($p in $projects) {
        $memDir = Join-Path $p.FullName "memory"
        if (Test-Path $memDir) {
            Get-ChildItem $memDir -File | Where-Object { $_.Name -ne "MEMORY.md" -and $_.Name -notmatch $consolidada } | ForEach-Object {
                $newName = "$($p.Name)__$($_.Name)"
                Copy-Item -Path $_.FullName -Destination (Join-Path $targetMemory $newName) -Force
                $copied++
            }
        } else { $skipped++ }
    }
    Write-Host "Copiados $copied arquivos de memoria ($skipped projetos sem memoria)" -ForegroundColor Green

    $repetidas = 0
    foreach ($f in @(Get-ChildItem $targetMemory -File)) {
        $resto = $f.Name
        $dono = $null
        $voltas = 0
        while ($resto -match $consolidada) {
            $dono = $Matches[1]
            $resto = $resto.Substring($Matches[0].Length)
            $voltas++
        }
        if ($voltas -gt 1 -and (Test-Path -LiteralPath (Join-Path $bpRoot "$dono\memory\$resto"))) {
            [System.IO.File]::Delete("\\?\$($f.FullName)")
            $repetidas++
        }
    }
    if ($repetidas -gt 0) { Write-Host "Apagadas $repetidas copias repetidas de memoria" -ForegroundColor Green }

    # Gera MEMORY.md rico (com description de frontmatter, secoes por tipo + por projeto)
    $lines = @(
        "# Memoria consolidada - espelho do capybara-memory",
        "",
        "Auto-gerada por ``setup.ps1`` em $(Get-Date -Format 'yyyy-MM-dd HH:mm'). Cada arquivo tem prefixo ``<projeto>__`` pra evitar colisao.",
        "",
        "**Overview completo dos projetos:** ler ``CLAUDE.md`` na raiz do capybara-memory.",
        ""
    )
    $files = @(Get-ChildItem $targetMemory -File -Filter '*.md' | Where-Object { $_.Name -ne 'MEMORY.md' -and $_.Name -match '^.+__.+$' })

    # Indexar com metadata
    $indexed = $files | ForEach-Object {
        $shortName = ($_.Name -split '__', 2)[1]
        $proj = ($_.Name -split '__', 2)[0]
        [PSCustomObject]@{
            File = $_.Name
            Short = $shortName
            Project = $proj
            Description = Get-FrontmatterField -filePath $_.FullName -field 'description'
            Type = Get-FrontmatterField -filePath $_.FullName -field 'type'
        }
    }

    # Secao por tipo
    $lines += "## Indice por tipo"
    $lines += ""
    foreach ($typeName in @('user','feedback','project','reference')) {
        $byType = @($indexed | Where-Object { $_.Type -eq $typeName } | Sort-Object Project, Short)
        if ($byType.Count -eq 0) { continue }
        $lines += "### $typeName ($($byType.Count))"
        foreach ($m in $byType) {
            $desc = if ($m.Description) { " - $($m.Description)" } else { "" }
            $lines += "- **[$($m.Project)]** [$($m.Short)]($($m.File))$desc"
        }
        $lines += ""
    }

    $untyped = @($indexed | Where-Object { -not $_.Type })
    if ($untyped.Count -gt 0) {
        $lines += "### (sem type) ($($untyped.Count))"
        foreach ($m in $untyped) {
            $desc = if ($m.Description) { " - $($m.Description)" } else { "" }
            $lines += "- **[$($m.Project)]** [$($m.Short)]($($m.File))$desc"
        }
        $lines += ""
    }

    # Secao por projeto (resumida — so contagem, sem listar arquivos individuais)
    $lines += "## Indice por projeto"
    $lines += ""
    $byProject = $indexed | Group-Object Project | Sort-Object Name
    foreach ($g in $byProject) {
        $lines += "- **$($g.Name)** ($($g.Count) arquivos)"
    }

    $memoryMd = Join-Path $targetMemory "MEMORY.md"
    if ((Test-Path -LiteralPath $memoryMd) -and -not (Test-IndiceGerado $memoryMd)) { Save-Antes $memoryMd 'memoria-do-capybara\MEMORY.md' }
    ($lines -join "`n") | Out-File -FilePath $memoryMd -Encoding utf8 -Force
    Write-Host "MEMORY.md (rico, por tipo + por projeto) gerado em: $memoryMd" -ForegroundColor Green

    # Restaura globais
    Write-Host ""
    Write-Host "Restaurando globais ~/.claude/{skills,agents,commands,CLAUDE.md}..." -ForegroundColor Cyan
    $globalBackup = Join-Path $memRepo "backups\global"
    foreach ($sub in @('skills','agents','commands')) {
        $src = Join-Path $globalBackup $sub
        $dst = Join-Path $claudeHome $sub
        if (Test-Path $src) {
            $count = Restore-Pasta $src $dst $sub "backups/global/$sub"
            if ($count -gt 0) { Write-Host "  Restaurado: ~/.claude/$sub ($count arquivos)" -ForegroundColor Green }
        }
    }
    $srcGlobalMd = Join-Path $globalBackup "CLAUDE.md"
    if (Test-Path $srcGlobalMd) {
        if (Restore-Arquivo $srcGlobalMd (Join-Path $claudeHome "CLAUDE.md") "CLAUDE.md" 'backups/global/CLAUDE.md') {
            Write-Host "  Restaurado: ~/.claude/CLAUDE.md" -ForegroundColor Green
        }
    }

    # Materializa arquivos Git LFS (chats grandes) antes do restore.
    # Sem isso, o restore copiaria o ponteiro LFS em vez do conteudo real.
    $atributos = Join-Path $memRepo '.gitattributes'
    $usaLfs = (Test-Path -LiteralPath $atributos) -and (Get-Content -LiteralPath $atributos -Raw) -match 'filter=lfs'
    $lfsOk = $false
    if ($usaLfs) {
        Write-Host ""
        Write-Host "Materializando arquivos Git LFS (chats grandes)..." -ForegroundColor Cyan
        try { & git lfs version *> $null; $lfsOk = ($LASTEXITCODE -eq 0) } catch { $lfsOk = $false }
    }
    if ($lfsOk) {
        Push-Location $memRepo
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & git lfs install --skip-repo 2>&1 | Out-Null
            & git lfs pull 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { Write-Host "  git lfs pull OK" -ForegroundColor Green }
            else { Write-Host "  AVISO: o git lfs pull falhou. Se algum chat grande vier como ponteiro, rode git lfs pull em $memRepo" -ForegroundColor Yellow }
        } finally {
            $ErrorActionPreference = $prev
            Pop-Location
        }
    } elseif ($usaLfs) {
        Write-Host "  AVISO: git-lfs nao instalado. Chats grandes virao como ponteiro." -ForegroundColor Yellow
        Write-Host "         Instale: winget install GitHub.GitLFS  e depois rode git lfs pull em $memRepo" -ForegroundColor Yellow
    }

    # Restaura per-projeto
    Write-Host ""
    Write-Host "Restaurando skills/agents/commands per-projeto..." -ForegroundColor Cyan
    $cfg = Read-SourcesConfig $repoRoot
    $restoredPer = 0
    $backupProjects = Get-ChildItem (Join-Path $memRepo "backups\projects") -Directory -ErrorAction SilentlyContinue
    foreach ($bp in $backupProjects) {
        $targetProj = Find-ProjetoLocal $bp.Name $bp.FullName $cfg
        if (-not $targetProj) { continue }

        $encodedProj = Get-CodigoDaPasta $targetProj
        if ((Get-ProjectName -encoded $encodedProj -repoRoot $repoRoot -scanRoots $cfg.scan_roots).Name -ne $bp.Name) { continue }
        $daCopia = "$(Get-PrefixoViva $encodedProj)backups/projects/$($bp.Name)"

        # Restaura memoria live em ~/.claude/projects/<encoded>/memory/ (nunca por cima do que mudou neste PC)
        $memBackup = Join-Path $bp.FullName "memory"
        if (Test-Path $memBackup) {
            $liveMem = Join-Path $claudeHome "projects\$encodedProj\memory"
            $gerado = Test-IndiceGerado (Join-Path $liveMem 'MEMORY.md')
            $memFiles = @(Get-ChildItem $memBackup -Recurse -File -ErrorAction SilentlyContinue | Where-Object { -not $gerado -or ($_.Name -ne 'MEMORY.md' -and $_.Name -notmatch $consolidada) })
            if ($memFiles.Count -gt 0) {
                $restored = 0
                foreach ($mf in $memFiles) {
                    $rel = $mf.FullName.Substring($memBackup.Length + 1)
                    $restored += Restore-Arquivo $mf.FullName (Join-Path $liveMem $rel) '' "$daCopia/memory/$($rel.Replace('\', '/'))"
                }
                if ($restored -gt 0) {
                    Write-Host "  Restaurado: ~/.claude/projects/$encodedProj/memory ($restored arquivos)" -ForegroundColor Green
                    $restoredPer++
                }
            }
        }

        # Restaura chats .jsonl (descomprime .gz -> ~/.claude/projects/<encoded>/, add-only)
        $chatsBackup = Join-Path $bp.FullName "chats"
        if (Test-Path $chatsBackup) {
            $liveProjDir = Join-Path $claudeHome "projects\$encodedProj"
            $restoredChats = Restore-ProjectChats $chatsBackup $liveProjDir $false
            if ($restoredChats -gt 0) {
                Write-Host "  Restaurado: ~/.claude/projects/$encodedProj ($restoredChats chats .jsonl)" -ForegroundColor Green
                $restoredPer++
            }
        }

        foreach ($sub in @('skills','agents','commands')) {
            $srcSub = Join-Path $bp.FullName $sub
            if (-not (Test-Path $srcSub)) { continue }
            $count = Restore-Pasta $srcSub (Join-Path $targetProj ".claude\$sub") "projetos\$($bp.Name)\$sub" "$daCopia/$sub"
            if ($count -eq 0) { continue }
            Write-Host "  Restaurado: $($bp.Name)/.claude/$sub ($count arquivos)" -ForegroundColor Green
            $restoredPer++
        }
    }
    if ($restoredPer -eq 0) {
        Write-Host "  (nenhum skill/agent/command per-projeto pra restaurar)" -ForegroundColor Yellow
    }
    Write-Enviados $memRepo $enviados
    if ($soDaqui -gt 0) {
        Write-Host ""
        Write-Host "$soDaqui arquivo(s) voce mudou neste PC e ainda nao enviou. Ficaram como estao. Para enviar: sync.cmd" -ForegroundColor Yellow
    }
    if ($guardados -gt 0) {
        Write-Host ""
        Write-Host "$guardados arquivo(s) deste PC eram diferentes do backup. A versao daqui ficou em $guarda" -ForegroundColor Yellow
        Get-ChildItem (Split-Path $guarda -Parent) -Directory | Sort-Object Name -Descending | Select-Object -Skip 10 | Remove-Item -Recurse -Force
    }
}

$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    Write-Host "Memorias: nada restaurado ($bloqueio)" -ForegroundColor Yellow
} else {
    Restore-Memorias
}

# Instala a biblioteca Capybara de skills do proprio repo
Write-Host ""
Write-Host "Instalando skills Capybara globais..." -ForegroundColor Cyan
$skillsScript = Join-Path $repoRoot "skills.ps1"
if (Test-Path $skillsScript) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $skillsScript install
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  AVISO: skills.ps1 install falhou (ec=$LASTEXITCODE)" -ForegroundColor Yellow
    }
} else {
    Write-Host "  skills.ps1 nao encontrado; pulando" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Instalando descoberta global dos comandos Capybara..." -ForegroundColor Cyan
if (Get-Command Install-CapybaraCommandDiscovery -ErrorAction SilentlyContinue) {
    $discovery = Install-CapybaraCommandDiscovery -RepoRoot $repoRoot
    Write-Host "  PATH user: $($discovery.UserPathReason)" -ForegroundColor Green
    if ($discovery.ShimDir) {
        Write-Host "  Shims: $($discovery.ShimWritten) escritos, $($discovery.ShimSkipped) preservados em $($discovery.ShimDir)" -ForegroundColor Green
    }
    foreach ($warning in @($discovery.Warnings)) {
        Write-Host "  AVISO: $warning" -ForegroundColor Yellow
    }
} else {
    Write-Host "  lib-command-discovery.ps1 nao encontrada; pulando" -ForegroundColor Yellow
}

# Pre-commit hook
Write-Host ""
Write-Host "Ativando pre-commit hook..." -ForegroundColor Cyan
$hooksPath = Join-Path $repoRoot "hooks"
if ((Test-Path $hooksPath) -and (Test-Path (Join-Path $repoRoot '.git'))) {
    Push-Location $repoRoot
    try {
        & git config core.hooksPath "hooks" 2>&1 | Out-Null
        Write-Host "  git config core.hooksPath = hooks" -ForegroundColor Green
    } finally { Pop-Location }
}

Write-Host ""
Write-Host "OK!" -ForegroundColor Green
if ($bloqueio) {
    Write-Host ""
    Write-Host "Se quiser as memorias neste PC tambem: memoria.cmd ligar"
}
