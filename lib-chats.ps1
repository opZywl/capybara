# lib-chats.ps1 - Backup/restore das conversas .jsonl do Claude Code (RAW, sem compressao).
# Dot-source pra usar: . "$PSScriptRoot\lib-chats.ps1"
#
# Os chats ficam soltos na RAIZ de ~/.claude/projects/<encoded>/ (fora de memory/).
# Backup:  copia cada .jsonl -> backups/projects/<proj>/chats/<sessao>.jsonl (raw).
#          Upsert por hash (copia se faltando ou mudou); NUNCA deleta - preserva
#          sessoes que o Claude Code ja limpou local.
# Restore: copia backups/projects/<proj>/chats/*.jsonl -> ~/.claude/projects/<encoded-local>/
#          (add-only, nunca sobrescreve).
#
# Arquivos > 100MB (limite do GitHub) devem ser rastreados via Git LFS no
# .gitattributes do capybara-memory (ex: backups/projects/minha-loja/chats/*.jsonl). O conteudo
# continua raw; o LFS so muda como o git armazena/transfere o blob.

function Backup-ProjectChats {
    param(
        [string]$encodedProjDir,
        [string]$projName,
        [string]$bpRoot,
        [bool]$dryRun = $false
    )
    $srcFiles = @(Get-ChildItem $encodedProjDir -File -Filter '*.jsonl' -ErrorAction SilentlyContinue)
    if ($srcFiles.Count -eq 0) { return 0 }

    $chatsDir = Join-Path (Join-Path $bpRoot $projName) "chats"
    $changes = 0
    foreach ($f in $srcFiles) {
        $dst = Join-Path $chatsDir $f.Name
        $need = $true
        if (Test-Path $dst) {
            $hSrc = (Get-FileHash -Algorithm SHA256 $f.FullName).Hash
            $hDst = (Get-FileHash -Algorithm SHA256 $dst).Hash
            if ($hSrc -eq $hDst) { $need = $false }
        }
        if ($need) {
            if (-not $dryRun) {
                if (-not (Test-Path $chatsDir)) { New-Item -ItemType Directory -Force -Path $chatsDir | Out-Null }
                Copy-Item -Path $f.FullName -Destination $dst -Force
            }
            $changes++
        }
    }
    return $changes
}

function Restore-ProjectChats {
    param(
        [string]$chatsDir,
        [string]$targetEncodedDir,
        [bool]$overwrite = $false
    )
    if (-not (Test-Path $chatsDir)) { return 0 }
    $files = @(Get-ChildItem $chatsDir -File -Filter '*.jsonl' -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) { return 0 }
    if (-not (Test-Path $targetEncodedDir)) { New-Item -ItemType Directory -Force -Path $targetEncodedDir | Out-Null }
    $restored = 0
    foreach ($f in $files) {
        $dst = Join-Path $targetEncodedDir $f.Name
        if ((Test-Path $dst) -and -not $overwrite) { continue }
        Copy-Item -Path $f.FullName -Destination $dst -Force
        $restored++
    }
    return $restored
}
