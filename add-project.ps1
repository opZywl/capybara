# add-project.ps1 - Adiciona path em sources.json
#
# Uso:
#   add-project.cmd <path>             adiciona como extra_project (path completo)
#   add-project.cmd <path> --nome <n>  usa a copia chamada <n> (junta com a de outro PC, ou de antes de mudar a pasta de lugar)
#   add-project.cmd <path> --root      adiciona como scan_root (varre filhos pra resolver source)
#   add-project.cmd <path> --watch     adiciona em scan_root + discovery.scan_paths (= --root + discover veria deste path)
#   add-project.cmd --no-sync          pula sync apos adicionar

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"

$asRoot = $args -contains '--root'
$asWatch = $args -contains '--watch'
$noSync = $args -contains '--no-sync'
$ondeNome = [array]::IndexOf($args, '--nome')
$nomePedido = if ($ondeNome -ge 0) { "$($args[$ondeNome + 1])" }
$inputPath = for ($i = 0; $i -lt $args.Count; $i++) { if ($args[$i] -notlike '--*' -and ($ondeNome -lt 0 -or $i -ne $ondeNome + 1)) { $args[$i]; break } }

if (-not $inputPath -or ($ondeNome -ge 0 -and $nomePedido -notmatch '^[^-\\/:*?"<>|][^\\/:*?"<>|]*$')) {
    Write-Host "Uso:" -ForegroundColor Yellow
    Write-Host "  add-project.cmd <path>             adiciona como extra_project"
    Write-Host "  add-project.cmd <path> --nome <n>  usa a copia chamada <n>, de outro PC ou de antes de mudar a pasta de lugar"
    Write-Host "  add-project.cmd <path> --root      adiciona como scan_root (varre filhos)"
    Write-Host "  add-project.cmd <path> --watch     adiciona em scan_root + discovery.scan_paths"
    Write-Host "  add-project.cmd <path> --no-sync   pula sync apos adicionar"
    exit 1
}

if (-not (Test-Path $inputPath)) {
    Write-Host "ERRO: path nao existe: $inputPath" -ForegroundColor Red
    exit 1
}
$abs = (Resolve-Path $inputPath).Path.TrimEnd('\')

# Le sources.json bruto (preserva discovery section se existir)
try { $raw = Read-SourcesJson $repoRoot } catch {
    Write-Host "ERRO: sources.json invalido, nada foi mudado. Conserte o arquivo e rode de novo: $repoRoot\sources.json" -ForegroundColor Red
    exit 1
}

if (-not $raw) {
    $raw = [PSCustomObject]@{
        scan_roots = @((Read-SourcesConfig $repoRoot).scan_roots)
        extra_projects = [PSCustomObject]@{}
    }
}

function Ensure-Array($v) {
    if ($null -eq $v) { return @() }
    if ($v -is [string]) { return @($v) }
    return @($v)
}

if ($asWatch -or $asRoot) {
    $currentRoots = Ensure-Array $raw.scan_roots
    if ($currentRoots -notcontains $abs) {
        $currentRoots = @($currentRoots) + @($abs)
        if ($raw.PSObject.Properties.Name -contains 'scan_roots') {
            $raw.scan_roots = $currentRoots
        } else {
            $raw | Add-Member -NotePropertyName 'scan_roots' -NotePropertyValue $currentRoots -Force
        }
        Write-Host "Adicionado em scan_roots: $abs" -ForegroundColor Green
    } else {
        Write-Host "Ja existia em scan_roots: $abs" -ForegroundColor Yellow
    }

    if ($asWatch) {
        if (-not $raw.discovery) {
            $raw | Add-Member -NotePropertyName 'discovery' -NotePropertyValue ([PSCustomObject]@{ scan_paths = @() }) -Force
        }
        $currentScan = Ensure-Array $raw.discovery.scan_paths
        if ($currentScan -notcontains $abs) {
            $currentScan = @($currentScan) + @($abs)
            if ($raw.discovery.PSObject.Properties.Name -contains 'scan_paths') {
                $raw.discovery.scan_paths = $currentScan
            } else {
                $raw.discovery | Add-Member -NotePropertyName 'scan_paths' -NotePropertyValue $currentScan -Force
            }
            Write-Host "Adicionado em discovery.scan_paths: $abs" -ForegroundColor Green
        } else {
            Write-Host "Ja existia em discovery.scan_paths: $abs" -ForegroundColor Yellow
        }
    }
} else {
    $cfg = Read-SourcesConfig $repoRoot
    $name = $nomePedido
    if (-not $name) { $name = (Get-ProjectName -encoded (Get-CodigoDaPasta $abs) -repoRoot $repoRoot -scanRoots $cfg.scan_roots).Name }
    $dono = Find-ProjetoLocal $name (Get-MemoryPath $repoRoot "backups\projects\$name") $cfg -SoCopia
    if ($dono -and (Get-CodigoDaPasta $dono) -ne (Get-CodigoDaPasta $abs)) {
        Write-Host "ERRO: $name ja e o nome de $dono. Escolha outro: add-project.cmd `"$abs`" --nome <nome>" -ForegroundColor Red
        exit 1
    }
    if (-not $raw.extra_projects) {
        $raw | Add-Member -NotePropertyName 'extra_projects' -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    foreach ($p in @($raw.extra_projects.PSObject.Properties)) {
        if ($p.Name -ne $name -and (Get-CodigoDaPasta "$($p.Value)") -eq (Get-CodigoDaPasta $abs)) { $raw.extra_projects.PSObject.Properties.Remove($p.Name) }
    }
    $existing = $raw.extra_projects.PSObject.Properties.Name -contains $name
    if ($existing) {
        $raw.extra_projects.$name = $abs
    } else {
        $raw.extra_projects | Add-Member -NotePropertyName $name -NotePropertyValue $abs -Force
    }
    Write-Host "Adicionado em extra_projects: $name -> $abs" -ForegroundColor Green
}

Write-SourcesJson $repoRoot $raw

if (-not $noSync) {
    Write-Host ""
    Write-Host "sources.json atualizado. Rodando sync pra capturar agora..." -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "sync.ps1")
}
