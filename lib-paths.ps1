# lib-paths.ps1 - Helpers compartilhados pelos scripts.
# Dot-source pra usar: . "$PSScriptRoot\lib-paths.ps1"

# O painel do widget le a saida como UTF-8
if ($env:CAPYBARA_PAINEL) { try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {} }

function Convert-NomeCodificado([string]$texto) {
    return ($texto -creplace '[^A-Za-z0-9]', '-')
}

function Get-EncodedName {
    param([string]$absPath)
    if ($absPath -match '^([A-Za-z]):(.*)$') {
        $drive = $Matches[1].ToLower()
        return "$drive-" + (Convert-NomeCodificado $Matches[2])
    }
    return (Convert-NomeCodificado $absPath).TrimStart('-')
}

function Get-CodigoDaPasta([string]$pasta) {
    $limpa = $pasta.TrimEnd('\', '/')
    if ($limpa -match '^[A-Za-z]:$') { $limpa += '\' }
    return (Get-EncodedName $limpa)
}

# Decodifica encoded -> source path real fazendo walk do filesystem.
# Em cada nivel tenta o nome mais longo primeiro (espaco, acento, _ . - todos viram - no encoding).
function Resolve-EncodedPath {
    param([string]$encoded)

    if ($encoded -notmatch '^([A-Za-z])--(.*)$') { return $null }
    return (Find-PathByEncoded "$($Matches[1].ToUpper()):\" $Matches[2])
}

function Find-PathByEncoded {
    param([string]$dir, [string]$resto)

    if (-not $resto) { return $dir }
    $candidatos = @(foreach ($filho in @(Get-ChildItem -LiteralPath $dir -Directory -Force -ErrorAction SilentlyContinue)) {
        $codigo = Convert-NomeCodificado $filho.Name
        if ($codigo -ieq $resto -or $resto.StartsWith("$codigo-", [StringComparison]::OrdinalIgnoreCase)) {
            [PSCustomObject]@{ Caminho = $filho.FullName; Codigo = $codigo }
        }
    })
    foreach ($c in @($candidatos | Sort-Object { $_.Codigo.Length } -Descending)) {
        if ($c.Codigo.Length -eq $resto.Length) { return $c.Caminho }
        $achado = Find-PathByEncoded $c.Caminho $resto.Substring($c.Codigo.Length + 1)
        if ($achado) { return $achado }
    }
    return $null
}

$script:pushTravado = 'envio-de-memorias-desligado-neste-pc'

function Read-SourcesJson {
    param([string]$repoRoot)
    $cfgPath = Join-Path $repoRoot "sources.json"
    if (-not (Test-Path -LiteralPath $cfgPath)) { return $null }
    $texto = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 -ErrorAction Stop
    if (-not "$texto".Trim()) { throw "sources.json vazio" }
    return ($texto | ConvertFrom-Json)
}

function Write-SourcesJson {
    param([string]$repoRoot, $cfg)
    [System.IO.File]::WriteAllText((Join-Path $repoRoot "sources.json"), ($cfg | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
}

function Get-MemoryRepo {
    param([string]$repoRoot)
    $dir = $null
    try { $dir = (Read-SourcesJson $repoRoot).memory_repo } catch { }
    if ($dir) { return ([string]$dir).TrimEnd('\', '/') }
    return (Join-Path (Split-Path $repoRoot -Parent) "capybara-memory")
}

function Get-MemoryPath {
    param([string]$repoRoot, [string]$dentro)
    return [System.IO.Path]::Combine((Get-MemoryRepo $repoRoot), $dentro)
}

function Test-PushTravado {
    param([string]$repoRoot)
    $cfgGit = Get-MemoryPath $repoRoot ".git\config"
    return ([System.IO.File]::Exists($cfgGit) -and [System.IO.File]::ReadAllText($cfgGit).Contains($script:pushTravado))
}

function Test-MemoriaDesligada {
    param([string]$repoRoot)
    $sync = $null
    try { $sync = (Read-SourcesJson $repoRoot).sync } catch { }
    return ("$sync" -match '^(false|0|nao|no|off|desligado)$' -or (Test-PushTravado $repoRoot))
}

function Get-MemoriaBloqueio {
    param([string]$repoRoot)
    if (Test-MemoriaDesligada $repoRoot) { return "memorias desligadas neste PC. Pra ligar: memoria.cmd ligar" }
    try { $null = Read-SourcesJson $repoRoot } catch { return "sources.json invalido: conserte o arquivo antes de sincronizar" }
    if (-not (Test-Path -LiteralPath (Get-MemoryPath $repoRoot ".git"))) { return "repositorio de memorias nao encontrado em $(Get-MemoryRepo $repoRoot). Pra baixar e ligar: memoria.cmd ligar" }
    return $null
}

function Get-ComandoHook([string]$script, [string]$argumentos) {
    return 'cd "' + (Split-Path $script -Parent).Replace('\', '/') + '" && MSYS_NO_PATHCONV=1 cmd.exe /d /c ".\' + (Split-Path $script -Leaf) + '" ' + $argumentos
}

function Test-IsCapybaraSyncEntry($entry) {
    $comandos = @($entry.command) + @($entry.hooks | ForEach-Object { $_.command })
    return @($comandos -match 'sync\.(cmd|sh).*--background').Count -gt 0
}

function Remove-ComandoDoHook($entradas, [string]$padrao) {
    foreach ($entrada in @($entradas)) {
        if ($null -eq $entrada -or $entrada.command -match $padrao) { continue }
        if (@($entrada.hooks | Where-Object { $_.command -match $padrao }).Count -gt 0) {
            $ficam = @($entrada.hooks | Where-Object { $_.command -notmatch $padrao })
            if ($ficam.Count -eq 0) { continue }
            $entrada.hooks = $ficam
        }
        $entrada
    }
}

function Test-HookEnvio {
    $settings = Join-Path $env:USERPROFILE ".claude\settings.json"
    return ((Test-Path -LiteralPath $settings) -and ((Get-Content -LiteralPath $settings -Raw) -match 'sync\.(cmd|sh).{0,4}\s--background'))
}

function Get-BackupProjects {
    param([string]$repoRoot)
    $bp = Get-MemoryPath $repoRoot "backups\projects"
    if (-not (Test-Path $bp)) {
        Write-Host "Memorias nao encontradas em $bp. Pra baixar e ligar: memoria.cmd ligar" -ForegroundColor Red
        exit 1
    }
    return $bp
}

$script:SourceIndexCache = @{}
$script:ProjectNameCache = @{}
$script:BackupDirsCache = @{}
$script:DonosCache = @{}
$script:ExtrasCache = @{}

$script:indiceGerado = '^\W*# Memoria consolidada'

function Get-IdCopia([string]$memRepo, [bool]$cria = $false) {
    $git = [System.IO.Path]::Combine($memRepo, '.git')
    if (-not [System.IO.Directory]::Exists($git)) { $git = "$(& git -C $memRepo rev-parse --absolute-git-dir)" }
    $arquivo = [System.IO.Path]::Combine($git, 'capybara-id')
    if ($cria -and -not [System.IO.File]::Exists($arquivo)) { [System.IO.File]::WriteAllText($arquivo, [guid]::NewGuid().ToString('N')) }
    if ([System.IO.File]::Exists($arquivo)) { return [System.IO.File]::ReadAllText($arquivo).Trim() }
    return ''
}

function New-Enviados { return @{ Marca = @{}; Estado = @{} } }

function Get-EstadoArquivo([System.IO.FileInfo]$f) { return "$($f.Length):$($f.LastWriteTimeUtc.Ticks)" }

function Set-Enviado($lista, [string]$chave, [string]$marca, [string]$estado) {
    $lista.Marca[$chave] = $marca
    $lista.Estado[$chave] = $estado
}

function Read-Enviados([string]$memRepo) {
    $lista = New-Enviados
    $arquivo = Join-Path $env:USERPROFILE '.claude\capybara-enviados.txt'
    if (-not [System.IO.File]::Exists($arquivo)) { return $lista }
    $linhas = [System.IO.File]::ReadAllLines($arquivo)
    $id = Get-IdCopia $memRepo
    if (-not $id -or $linhas.Count -eq 0 -or $linhas[0] -ne "# $id") { return $lista }
    foreach ($linha in $linhas) {
        if ($linha -match '^([0-9a-f]{64})  ([^\t]+)\t?(.*)$') { Set-Enviado $lista $Matches[2] $Matches[1] $Matches[3] }
    }
    return $lista
}

function Write-Enviados([string]$memRepo, $lista) {
    $casa = Join-Path $env:USERPROFILE '.claude'
    if (-not [System.IO.Directory]::Exists($casa)) { return }
    $chaves = [string[]]@($lista.Marca.Keys)
    [Array]::Sort($chaves, [StringComparer]::Ordinal)
    $texto = [System.Text.StringBuilder]::new("# $(Get-IdCopia $memRepo $true)`n")
    foreach ($chave in $chaves) { $null = $texto.Append("$($lista.Marca[$chave])  $chave`t$($lista.Estado[$chave])`n") }
    [System.IO.File]::WriteAllText((Join-Path $casa 'capybara-enviados.txt'), $texto.ToString(), [System.Text.UTF8Encoding]::new($false))
}

function Get-FileSha256([string]$path) {
    if (-not $script:sha256) { $script:sha256 = [System.Security.Cryptography.SHA256]::Create() }
    $stream = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite, Delete')
    try { return [BitConverter]::ToString($script:sha256.ComputeHash($stream)).Replace('-', '').ToLowerInvariant() } finally { $stream.Dispose() }
}

function Get-PrefixoViva([string]$encoded) { return $encoded.ToLowerInvariant() + '|' }

function Get-CopiaDaChave([string]$chave) { return $chave.Substring($chave.IndexOf('|') + 1) }

function Test-SemMudancaAqui([string]$memRepo, [string]$chave, [string]$arquivo, [string]$marca, $lista) {
    if ($lista.Marca[$chave]) { return $lista.Marca[$chave] -eq $marca }
    $ErrorActionPreference = 'Continue'
    $objeto = & git -C $memRepo hash-object "--path=$(Get-CopiaDaChave $chave)" -- $arquivo 2>$null
    if (-not $objeto) { return $false }
    return [bool](& git --literal-pathspecs -C $memRepo log -1 --format=%h "--find-object=$objeto" origin/main -- (Get-CopiaDaChave $chave) 2>$null)
}

function Test-IndiceGerado([string]$arquivo) {
    return ((Test-Path -LiteralPath $arquivo) -and "$(Get-Content -LiteralPath $arquivo -TotalCount 1)" -match $script:indiceGerado)
}

function Get-PadraoConsolidada([string]$bpRoot) {
    $nomes = @(Get-ChildItem -LiteralPath $bpRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { [regex]::Escape($_.Name) } | Sort-Object Length -Descending)
    if ($nomes.Count -eq 0) { return '^$' }
    return "^($($nomes -join '|'))__"
}

function Get-SourceIndex {
    param([string]$repoRoot)
    if ($script:SourceIndexCache.ContainsKey($repoRoot)) { return $script:SourceIndexCache[$repoRoot] }
    $index = @{}
    $names = @()
    $bp = Get-MemoryPath $repoRoot "backups\projects"
    if (Test-Path $bp) {
        $existing = @(Get-ChildItem $bp -Directory -ErrorAction SilentlyContinue)
        $names = @($existing | ForEach-Object { $_.Name })
        foreach ($d in $existing) {
            $srcFile = Join-Path $d.FullName "SOURCE.txt"
            if (Test-Path $srcFile) {
                $cachedPath = "$(Get-Content -LiteralPath $srcFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)".Trim()
                if ($cachedPath) {
                    $enc = Get-CodigoDaPasta $cachedPath
                    if (-not $index.ContainsKey($enc)) { $index[$enc] = @{ Name = $d.Name; SourcePath = $cachedPath } }
                }
            }
        }
    }
    $script:BackupDirsCache[$repoRoot] = $names
    $script:SourceIndexCache[$repoRoot] = $index
    return $index
}

function Get-EncodedSuffix {
    param([string]$encoded, [array]$scanRoots)
    $best = $null
    foreach ($base in @(@($scanRoots) + @($env:USERPROFILE) | Where-Object { $_ })) {
        $prefix = (Get-EncodedName ([string]$base).TrimEnd('\', '/')) + '-'
        if ($encoded.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -and (-not $best -or $prefix.Length -gt $best.Length)) { $best = $prefix }
    }
    if ($best) { return $encoded.Substring($best.Length) }
    return ($encoded -replace '^[A-Za-z]--', '')
}

function Get-PartesDoCaminho([string]$caminho) {
    $partes = @($caminho -split '[\\/]' | Where-Object { $_ -and $_ -notmatch '^[A-Za-z]:$' })
    if ($partes.Count -eq 0) { $partes = @($caminho.Substring(0, 1)) }
    return ,$partes
}

function Get-ExtrasDoSources([string]$repoRoot) {
    if (-not $script:ExtrasCache.ContainsKey($repoRoot)) { $script:ExtrasCache[$repoRoot] = (Read-SourcesConfig $repoRoot).extra_projects }
    return $script:ExtrasCache[$repoRoot]
}

function Get-NivelNoScanRoot([string]$caminho, [array]$scanRoots) {
    $nivel = 1
    $maior = -1
    foreach ($root in $scanRoots) {
        $base = ([string]$root).Replace('/', '\').TrimEnd('\')
        if (-not $base -or $base.Length -le $maior -or -not $caminho.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase)) { continue }
        $maior = $base.Length
        $nivel = @($caminho.Substring($maior) -split '\\' | Where-Object { $_ }).Count
    }
    return $nivel
}

function Get-NomeGravado([string]$repoRoot, [string]$nome) {
    $null = Get-SourceIndex $repoRoot
    $iguais = @(@($script:BackupDirsCache[$repoRoot]) -eq $nome)
    if ($iguais.Count -gt 0) { return $iguais[0] }
    return $nome
}

function Get-NomeDaCopia {
    param([string]$caminho, [string]$repoRoot, [array]$scanRoots)
    if (-not $script:DonosCache.ContainsKey($repoRoot)) { $script:DonosCache[$repoRoot] = @{} }
    $donos = $script:DonosCache[$repoRoot]
    $cfg = @{ scan_roots = $scanRoots; extra_projects = Get-ExtrasDoSources $repoRoot }
    $codigo = Get-CodigoDaPasta $caminho
    $partes = Get-PartesDoCaminho $caminho
    $nivel = Get-NivelNoScanRoot $caminho $scanRoots
    $nome = ''
    $livre = ''
    for ($n = 1; $n -le $partes.Count; $n++) {
        $nome = $partes[($partes.Count - $n)..($partes.Count - 1)] -join '-'
        $dono = $donos[$nome]
        if (-not $dono) {
            $local = Find-ProjetoLocal $nome (Get-MemoryPath $repoRoot "backups\projects\$nome") $cfg -SoCopia
            if ($local) { $dono = Get-CodigoDaPasta $local }
        }
        if ($dono -eq $codigo) { return (Get-NomeGravado $repoRoot $nome) }
        if (-not $dono -and -not $livre -and $n -ge $nivel) { $livre = $nome }
    }
    if (-not $livre) { $livre = $nome }
    $donos[$livre] = $codigo
    return (Get-NomeGravado $repoRoot $livre)
}

function Get-ProjectName {
    param(
        [string]$encoded,
        [string]$repoRoot,
        [array]$scanRoots
    )

    $key = "$repoRoot|$($scanRoots -join '|')|$encoded"
    if (-not $script:ProjectNameCache.ContainsKey($key)) {
        $script:ProjectNameCache[$key] = Resolve-ProjectName -encoded $encoded -repoRoot $repoRoot -scanRoots $scanRoots
    }
    return $script:ProjectNameCache[$key]
}

function Resolve-ProjectName {
    param(
        [string]$encoded,
        [string]$repoRoot,
        [array]$scanRoots
    )

    # 1. Nome escolhido em sources.json, depois capybara-memory/backups/projects/*/SOURCE.txt
    $extras = Get-ExtrasDoSources $repoRoot
    foreach ($nome in @($extras.Keys)) {
        $extra = "$($extras[$nome])"
        if ($extra -and (Get-CodigoDaPasta $extra) -eq $encoded -and (Test-Path -LiteralPath $extra)) { return @{ Name = (Get-NomeGravado $repoRoot $nome); SourcePath = $extra } }
    }
    $index = Get-SourceIndex $repoRoot
    if ($index.ContainsKey($encoded)) {
        $hit = $index[$encoded]
        $extra = "$($extras[$hit.Name])"
        if (-not $extra -or -not (Test-Path -LiteralPath $extra)) { return @{ Name = $hit.Name; SourcePath = $hit.SourcePath } }
    }

    # 2. Walk filesystem nos scan roots
    foreach ($root in $scanRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $base = ([string]$root).TrimEnd('\', '/')
        $prefixo = (Get-EncodedName $base) + '-'
        if (-not $encoded.StartsWith($prefixo, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $resto = $encoded.Substring($prefixo.Length)
        $found = if ($resto) { Find-PathByEncoded "$base\" $resto }
        if ($found) {
            return @{ Name = (Get-NomeDaCopia $found $repoRoot $scanRoots); SourcePath = $found }
        }
    }

    # 3. Walk geral (drive root)
    $candidate = Resolve-EncodedPath $encoded
    if ($candidate) {
        return @{ Name = (Get-NomeDaCopia $candidate $repoRoot $scanRoots); SourcePath = $candidate }
    }

    $suffix = Get-EncodedSuffix -encoded $encoded -scanRoots $scanRoots
    $sameName = @($script:BackupDirsCache[$repoRoot] | Where-Object { (Convert-NomeCodificado $_) -ieq $suffix })
    if ($sameName.Count -eq 1) { return @{ Name = $sameName[0]; SourcePath = $null } }

    # 4. Fallback: derive nome do encoded
    return @{ Name = $suffix; SourcePath = $null }
}

function Get-FinaisDoCaminho([string]$caminho, [string]$nome) {
    if (-not $caminho) { return }
    $partes = Get-PartesDoCaminho $caminho
    for ($i = 0; $i -lt $partes.Count; $i++) {
        $fim = $partes[$i..($partes.Count - 1)] -join '\'
        if ($fim.Length -lt $nome.Length) { return }
        $fim
    }
}

function Find-ProjetoLocal {
    param([string]$nome, [string]$pastaBackup, $cfg, [switch]$SoCopia)
    $extra = $cfg.extra_projects[$nome]
    if ($extra -and (Test-Path -LiteralPath $extra)) { return [string]$extra }
    if ($SoCopia -and -not [System.IO.Directory]::Exists($pastaBackup)) { return $null }
    $arquivo = Join-Path $pastaBackup "SOURCE.txt"
    $guardado = ''
    if (Test-Path -LiteralPath $arquivo) {
        $guardado = "$(Get-Content -LiteralPath $arquivo -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)".Trim()
        if ($guardado -and (Test-Path -LiteralPath $guardado)) { return $guardado }
    }
    foreach ($fim in @(Get-FinaisDoCaminho $guardado $nome) + $nome) {
        foreach ($root in $cfg.scan_roots) {
            $cand = Join-Path $root $fim
            if (Test-Path -LiteralPath $cand) { return $cand }
        }
    }
    return $null
}

function Test-OtherMachineProject {
    param($info, [string]$bpRoot)
    return ((-not $info.SourcePath) -and (Test-Path -LiteralPath (Join-Path $bpRoot "$($info.Name)\SOURCE.txt")))
}

function Test-TrackedUpstream {
    param([string]$projectRoot, [string]$relativePath)
    if (-not $projectRoot) { return $false }
    if (-not (Test-Path (Join-Path $projectRoot ".git"))) { return $false }
    Push-Location $projectRoot
    try {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $out = & git ls-files -- $relativePath 2>&1
        $ec = $LASTEXITCODE
        $ErrorActionPreference = $prev
        return ($ec -eq 0 -and $out -and $out.ToString().Trim())
    } finally { Pop-Location }
}

function Read-SourcesConfig {
    param([string]$repoRoot)
    $cfgPath = Join-Path $repoRoot "sources.json"
    $defaultRoots = @(Split-Path $repoRoot -Parent)

    if (-not (Test-Path $cfgPath)) {
        return @{
            scan_roots = $defaultRoots
            extra_projects = @{}
            chat_projects = @()
        }
    }
    try {
        $cfg = Read-SourcesJson $repoRoot
    } catch {
        Write-Host "AVISO: sources.json invalido, usando defaults" -ForegroundColor Yellow
        return @{ scan_roots = $defaultRoots; extra_projects = @{}; chat_projects = @() }
    }
    $roots = @()
    if ($cfg.scan_roots) { $roots = @($cfg.scan_roots) }
    if ($roots.Count -eq 0) { $roots = $defaultRoots }
    $extra = @{}
    if ($cfg.extra_projects) {
        $cfg.extra_projects.PSObject.Properties | ForEach-Object { $extra[$_.Name] = $_.Value }
    }
    $chatProjects = @()
    if ($cfg.chat_projects) { $chatProjects = @($cfg.chat_projects) }
    return @{ scan_roots = $roots; extra_projects = $extra; chat_projects = $chatProjects }
}

function Get-DiscoveryConfig {
    param([string]$repoRoot)
    $defaults = @{
        scan_paths = @()
        markers = @('.git', 'package.json', 'pyproject.toml', 'Cargo.toml', 'go.mod', 'pom.xml', 'build.gradle', 'Pipfile', 'composer.json', 'mix.exs', 'Gemfile')
        exclude = @('node_modules', 'AppData', 'Program Files', 'Program Files (x86)', 'Windows', 'vendor', 'dist', 'build', 'target', '__pycache__', '.next', '.nuxt', '.venv', 'venv', '.gradle', 'bower_components', 'ProgramData')
        max_depth = 4
    }
    if ($env:USERPROFILE) {
        $defaults.scan_paths += $env:USERPROFILE
        foreach ($sub in @('Documents', 'Desktop', 'Downloads')) {
            $p = Join-Path $env:USERPROFILE $sub
            if (Test-Path $p) { $defaults.scan_paths += $p }
        }
    }
    foreach ($d in @((Split-Path $repoRoot -Parent), 'C:\dev', 'D:\dev', 'D:\', 'E:\', 'E:\dev')) {
        if (Test-Path $d) { $defaults.scan_paths += $d }
    }
    $defaults.scan_paths = @($defaults.scan_paths | Select-Object -Unique)

    try { $cfg = Read-SourcesJson $repoRoot } catch { return $defaults }
    if (-not $cfg.discovery) { return $defaults }
    $disc = $cfg.discovery
    $result = $defaults.Clone()
    if ($disc.scan_paths) { $result.scan_paths = @($disc.scan_paths) }
    if ($disc.markers)    { $result.markers = @($disc.markers) }
    if ($disc.exclude)    { $result.exclude = @($disc.exclude) }
    if ($disc.max_depth)  { $result.max_depth = [int]$disc.max_depth }
    return $result
}

function Test-IsExcludedPath {
    param([string]$path, [array]$excludePatterns)
    foreach ($pat in $excludePatterns) {
        if ($path -like "*\$pat" -or $path -like "*\$pat\*") { return $true }
    }
    return $false
}

function Find-ProjectDirs {
    param(
        [string]$root,
        [array]$markers,
        [array]$excludePatterns,
        [int]$maxDepth = 4,
        [int]$currentDepth = 0
    )
    $results = New-Object System.Collections.Generic.List[string]
    if ($currentDepth -gt $maxDepth -and $maxDepth -gt 0) { return $results }
    if (-not (Test-Path $root -PathType Container)) { return $results }
    if (Test-IsExcludedPath $root $excludePatterns) { return $results }

    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'

    $hasMarker = $false
    foreach ($m in $markers) {
        if (Test-Path (Join-Path $root $m)) { $hasMarker = $true; break }
    }
    if ($hasMarker) {
        $results.Add($root) | Out-Null
        $ErrorActionPreference = $prev
        return $results
    }

    $children = @(Get-ChildItem $root -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -notmatch '^\$' -and -not (Test-IsExcludedPath $_.FullName $excludePatterns)
    })
    $ErrorActionPreference = $prev
    foreach ($child in $children) {
        $sub = Find-ProjectDirs -root $child.FullName -markers $markers -excludePatterns $excludePatterns -maxDepth $maxDepth -currentDepth ($currentDepth + 1)
        foreach ($s in $sub) { $results.Add($s) | Out-Null }
    }
    return $results
}

# Semana ISO, a mesma do date +%G-W%V. O ano e o da quinta-feira: 01/01/2027 ainda e 2026-W53
function Get-SemanaIso([datetime]$data) {
    $quinta = $data.Date.AddDays(3 - (([int]$data.DayOfWeek + 6) % 7))
    return '{0:D4}-W{1:D2}' -f $quinta.Year, [int][math]::Floor(($quinta.DayOfYear - 1) / 7 + 1)
}

function Get-FrontmatterField {
    param([string]$filePath, [string]$field)
    if (-not (Test-Path $filePath)) { return $null }
    $lines = Get-Content $filePath -Encoding utf8 -ErrorAction SilentlyContinue
    if (-not $lines -or $lines.Count -eq 0) { return $null }
    if ($lines[0] -ne '---') { return $null }
    for ($i = 1; $i -lt [Math]::Min($lines.Count, 20); $i++) {
        if ($lines[$i] -eq '---') { return $null }
        if ($lines[$i] -match "^${field}:\s*(.+)$") {
            return $Matches[1].Trim()
        }
    }
    return $null
}
