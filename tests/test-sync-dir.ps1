# test-sync-dir.ps1 - Sync-Dir/Sync-File do sync.ps1: mesmo resultado, sem abrir arquivo quando tamanho e data decidem
# Roda via tests\run-all.cmd. SYNC_PS1=<caminho> testa outra copia do sync.ps1.

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'lib-paths.ps1')
$syncPs1 = if ($env:SYNC_PS1) { $env:SYNC_PS1 } else { Join-Path $repoRoot 'sync.ps1' }
$ast = [System.Management.Automation.Language.Parser]::ParseFile($syncPs1, [ref]$null, [ref]$null)
foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}

$passed = 0
$failed = 0
$failures = @()

function Check($nome, $ok) {
    if ($ok) { $script:passed++ } else { $script:failed++; $script:failures += "FAIL: $nome" }
}

function Write-Arq($path, $texto) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($path, $texto)
}

$base = Join-Path ([IO.Path]::GetTempPath()) ("capybara-syncdir-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$src = Join-Path $base 'src'
$dst = Join-Path $base 'dst'
$antes = [datetime]::UtcNow.AddHours(-3)
$memRepo = $base
$casaReal = $env:USERPROFILE
$env:USERPROFILE = Join-Path $base 'casa'
$lista = Join-Path $env:USERPROFILE '.claude\capybara-enviados.txt'
New-Item -ItemType Directory -Force -Path (Join-Path $base '.git'), (Split-Path $lista -Parent) | Out-Null
$enviadosAntes = New-Enviados
$enviadosAgora = New-Enviados
$enviadosPastas = [System.Collections.Generic.List[string]]::new()
$maisNovos = [System.Collections.Generic.HashSet[string]]::new()
$emDia = [System.Collections.Generic.HashSet[string]]::new()

try {
    Write-Arq "$src\igual.md" 'mesmo conteudo'
    Write-Arq "$src\igual-outra-data.md" 'mesmo conteudo 2'
    Write-Arq "$src\mesmo-tamanho.md" 'AAAA'
    Write-Arq "$src\tamanho-diferente.md" 'curto'
    Write-Arq "$src\novo.md" 'novo'
    Write-Arq "$src\sub\dir\profundo.md" 'profundo'
    Write-Arq "$src\.staging\x.md" 'ignorado'
    Write-Arq "$src\travado-tamanho.md" 'tamanho mudou'
    Write-Arq "$src\travado-igual.md" 'igual e travado'
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    Copy-Item "$src\igual.md" "$dst\igual.md"
    Copy-Item "$src\travado-igual.md" "$dst\travado-igual.md"
    Write-Arq "$dst\igual-outra-data.md" 'mesmo conteudo 2'
    [IO.File]::SetLastWriteTimeUtc("$dst\igual-outra-data.md", $antes)
    Write-Arq "$dst\mesmo-tamanho.md" 'BBBB'
    [IO.File]::SetLastWriteTimeUtc("$dst\mesmo-tamanho.md", $antes)
    Write-Arq "$dst\tamanho-diferente.md" 'bem mais comprido'
    Write-Arq "$dst\travado-tamanho.md" 'x'
    Write-Arq "$dst\sobrando.md" 'so no backup'
    Write-Arq "$dst\SOURCE.txt" 'C:\algum\lugar'
    Write-Arq "$dst\.trash\y.md" 'lixo'
    Write-Arq "$dst\de-outro-pc.md" 'nunca passou por aqui'
    Write-Arq "$src\mudou-la.md" 'versao velha'
    Write-Arq "$dst\mudou-la.md" 'versao nova, de outro PC'
    Write-Arq "$dst\apagado-aqui-mudou-la.md" 'versao nova, de outro PC'
    $velha = Get-FileSha256 "$src\mudou-la.md"
    Set-Enviado $enviadosAntes 'dst/sobrando.md' (Get-FileSha256 "$dst\sobrando.md") ''
    Set-Enviado $enviadosAntes 'dst/igual.md' (Get-FileSha256 "$dst\igual.md") ''
    Set-Enviado $enviadosAntes 'dst/mudou-la.md' $velha (Get-EstadoArquivo "$src\mudou-la.md")
    Set-Enviado $enviadosAntes 'dst/apagado-aqui-mudou-la.md' $velha ''
    Set-Enviado $enviadosAntes 'outra/pasta.md' $velha '12:34'

    $travas = @(
        [IO.File]::Open("$src\travado-tamanho.md", 'Open', 'Read', 'None'),
        [IO.File]::Open("$src\travado-igual.md", 'Open', 'Read', 'None'),
        [IO.File]::Open("$dst\travado-igual.md", 'Open', 'Read', 'None')
    )
    try {
        $erro = $null
        $n = $null
        try { $n = Sync-Dir $src $dst $true } catch { $erro = $_ }
        Check "dry: nao abre arquivo quando tamanho e data decidem ($erro)" (-not $erro)
        Check "dry: conta 6 mudancas (veio $n)" ($n -eq 6)
        Check "dry: o que mudou em outro PC e aqui nao, so avisa (veio $($maisNovos -join ' '))" ("$maisNovos" -eq 'dst/mudou-la.md')
        $erro = $null
        $n = $null
        try { $n = Sync-Dir $src $dst $true $true } catch { $erro = $_ }
        Check "dry addOnly: conta 5 mudancas (veio $n, $erro)" (-not $erro -and $n -eq 5)
    } finally {
        $travas | ForEach-Object { $_.Dispose() }
    }

    $n = Sync-Dir $src $dst $false
    Check "real: conta 6 mudancas (veio $n)" ($n -eq 6)
    $esperado = @(Get-ChildItem $src -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.(staging|trash)[\\/]' -and $_.Name -ne 'mudou-la.md' } | ForEach-Object { $_.FullName.Substring($src.Length) + '=' + [IO.File]::ReadAllText($_.FullName) }) | Sort-Object
    $obtido = @(Get-ChildItem $dst -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.(staging|trash)[\\/]' -and $_.Name -notin 'SOURCE.txt', 'de-outro-pc.md', 'mudou-la.md', 'apagado-aqui-mudou-la.md' } | ForEach-Object { $_.FullName.Substring($dst.Length) + '=' + [IO.File]::ReadAllText($_.FullName) }) | Sort-Object
    Check 'real: backup fica igual a origem' (($esperado -join '|') -eq ($obtido -join '|'))
    Check 'real: preserva SOURCE.txt, .trash e o que este PC nunca mandou' ((Test-Path "$dst\SOURCE.txt") -and (Test-Path "$dst\.trash\y.md") -and (Test-Path "$dst\de-outro-pc.md"))
    Check 'real: a versao nova do outro PC continua na copia' ([IO.File]::ReadAllText("$dst\mudou-la.md") -match 'versao nova')
    Check 'real: apagado aqui e mudado no outro PC nao sai da copia' (Test-Path "$dst\apagado-aqui-mudou-la.md")
    Save-Enviados
    $anotado = (Read-Enviados $memRepo).Marca
    Check 'lista: anota o que mandou, esquece o apagado e guarda as pastas que nao passaram agora' ($anotado['dst/sub/dir/profundo.md'] -eq (Get-FileSha256 "$src\sub\dir\profundo.md") -and -not $anotado['dst/sobrando.md'] -and $anotado['outra/pasta.md'] -eq $velha -and -not $anotado['dst/de-outro-pc.md'])
    [IO.File]::WriteAllText("$base\.git\capybara-id", 'outra copia')
    Check 'lista: nao vale para uma copia baixada de novo' ((Read-Enviados $memRepo).Marca.Count -eq 0)
    Check 'real: nao copia .staging' (-not (Test-Path "$dst\.staging"))
    $n = Sync-Dir $src $dst $false
    Check "real: segunda passada sem mudanca (veio $n)" ($n -eq 0)

    $fa = Join-Path $base 'settings.json'
    $fb = Join-Path $base 'global\settings.json'
    Write-Arq $fa '{"a":1}'
    Check 'Sync-File: dry conta destino ausente' ((Sync-File $fa $fb $true) -eq 1)
    Check 'Sync-File: copia' ((Sync-File $fa $fb $false) -eq 1)
    Check 'Sync-File: igual nao conta' ((Sync-File $fa $fb $false) -eq 0)
    [IO.File]::SetLastWriteTimeUtc($fb, $antes)
    Check 'Sync-File: igual com outra data nao conta' ((Sync-File $fa $fb $false) -eq 0)
    Write-Arq $fa '{"a":2}'
    Check 'Sync-File: mesmo tamanho e conteudo diferente conta' ((Sync-File $fa $fb $false) -eq 1)
    Check 'Sync-File: conteudo copiado' ([IO.File]::ReadAllText($fb) -eq '{"a":2}')
    Remove-Item $fa
    $enviadosAntes = $enviadosAgora
    Check 'Sync-File: origem apagada remove o backup' (((Sync-File $fa $fb $false) -eq 1) -and -not (Test-Path $fb))

    $arv = Join-Path $base 'arvore'
    Write-Arq "$arv\a.md" 'a'
    Write-Arq "$arv\sub\b.md" 'b'
    Write-Arq "$arv\sub\.trash" 'arquivo chamado .trash'
    Write-Arq "$arv\x\.staging\c.md" 'c'
    Write-Arq "$arv\.trash\d.md" 'd'
    Write-Arq "$arv\oculto\e.md" 'e'
    (Get-Item "$arv\oculto").Attributes = 'Hidden,Directory'
    Write-Arq "$arv\f-oculto.md" 'f'
    (Get-Item "$arv\f-oculto.md").Attributes = 'Hidden'
    cmd /c mklink /J "$arv\junc" "$arv\sub" | Out-Null
    $d120 = 'd' * 120
    Write-Arq "$arv\longa\curto.md" 'curto'
    Write-Arq "$arv\longa\$d120\perto.md" 'perto'
    cmd /c mkdir "\\?\$arv\longa\$d120\$('e' * 120)"
    [IO.File]::WriteAllText("\\?\$arv\longa\$d120\$('e' * 120)\longe.md", 'longe')
    $negado = New-Object System.Security.AccessControl.FileSystemAccessRule([Security.Principal.WindowsIdentity]::GetCurrent().Name, 'ListDirectory', 'Deny')
    foreach ($p in "$arv\.trash", "$arv\x\.staging") {
        $acl = Get-Acl $p
        $acl.AddAccessRule($negado)
        Set-Acl $p $acl
    }
    try {
        $esperado = @(Get-ChildItem $arv -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/]\.(staging|trash)[\\/]' } | ForEach-Object { $_.FullName.Substring($arv.Length) } | Sort-Object)
        $vazio = Join-Path $base 'vazio'
        $Error.Clear()
        $n = Sync-Dir $arv $vazio $true
        $errosLixo = @($Error | Where-Object { "$_ $($_.TargetObject)" -match '[\\/]\.(staging|trash)' }).Count
        Check "enumeracao: mesma contagem do Get-ChildItem ($($esperado.Count), veio $n)" ($n -eq $esperado.Count)
        Check "enumeracao: nao lista dentro de .staging/.trash ($errosLixo erro(s))" ($errosLixo -eq 0)
        $copia = Join-Path $base 'copia'
        $null = Sync-Dir $arv $copia $false
        $copiados = @(Get-ChildItem $copia -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($copia.Length) } | Sort-Object)
        Check "enumeracao: mesmos arquivos do Get-ChildItem ($($esperado -join ' '))" (($copiados -join '|') -eq ($esperado -join '|'))
    } finally {
        foreach ($p in "$arv\.trash", "$arv\x\.staging") {
            $acl = Get-Acl $p
            $acl.RemoveAccessRule($negado) | Out-Null
            Set-Acl $p $acl
        }
        cmd /c rmdir "$arv\junc"
        cmd /c rmdir /s /q "\\?\$arv\longa"
    }
} finally {
    $env:USERPROFILE = $casaReal
    Remove-Item $base -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "==== test-sync-dir ====" -ForegroundColor Cyan
Write-Host "passed: $passed" -ForegroundColor Green
Write-Host "failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
exit 0
