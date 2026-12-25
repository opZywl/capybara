# sync-sandbox.ps1 - capybara + capybara-memory de mentira (origin bare + home falsa) pros testes do sync.ps1
# Nao e suite: os testes fazem dot-source. SYNC_PS1=<caminho> testa outra copia do sync.ps1.

$script:repoReal = Split-Path -Parent $PSScriptRoot
$script:gitReal = (Get-Command git.exe -CommandType Application | Select-Object -First 1).Source

$script:passed = 0
$script:failed = 0
$script:failures = @()

function Check($nome, $ok) {
    if ($ok) { $script:passed++ } else { $script:failed++; $script:failures += "FAIL: $nome" }
}

function Exit-Suite($nome) {
    Write-Host ""
    Write-Host "==== $nome ====" -ForegroundColor Cyan
    Write-Host "passed: $script:passed" -ForegroundColor Green
    Write-Host "failed: $script:failed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
    $script:failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit [int]($script:failed -gt 0)
}

function Invoke-GitSbx {
    param([string]$dir)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & $script:gitReal -C $dir @args 2>&1
    $ErrorActionPreference = $prev
    if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') falhou: $($out -join ' | ')" }
    return $out
}

function New-SyncSandbox([string]$sufixo = '') {
    $syncPs1 = if ($env:SYNC_PS1) { $env:SYNC_PS1 } else { Join-Path $script:repoReal 'sync.ps1' }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('capybara-sbx-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + $sufixo)
    $sbx = @{
        Base = $base
        Raiz = Join-Path $base 'capybara'
        Mem = Join-Path $base 'capybara-memory'
        Home = Join-Path $base 'home'
        Origin = Join-Path $base 'capybara-memory.git'
        Bin = Join-Path $base 'bin'
    }
    $sbx.Memoria = Join-Path $sbx.Home '.claude\projects\c--fake-proj\memory'
    $sbx.Logs = Join-Path $sbx.Raiz 'logs'
    New-Item -ItemType Directory -Force -Path $sbx.Raiz, $sbx.Mem, $sbx.Memoria, $sbx.Bin, (Join-Path $base 'proj') | Out-Null
    Copy-Item $syncPs1 (Join-Path $sbx.Raiz 'sync.ps1')
    foreach ($f in 'lib-paths.ps1', 'lib-chats.ps1') { Copy-Item (Join-Path $script:repoReal $f) (Join-Path $sbx.Raiz $f) }
    $cfg = [ordered]@{ scan_roots = @((Join-Path $base 'proj')); extra_projects = @{}; chat_projects = @() }
    [IO.File]::WriteAllText((Join-Path $sbx.Raiz 'sources.json'), ($cfg | ConvertTo-Json))
    [IO.File]::WriteAllText((Join-Path $sbx.Mem 'README.md'), "memorias`n")
    [IO.File]::WriteAllText((Join-Path $sbx.Memoria 'MEMORY.md'), "- [a](a.md)`n")
    [IO.File]::WriteAllText((Join-Path $sbx.Memoria 'a.md'), "memoria a`n")
    $sbx.GitConfig = Join-Path $base 'gitconfig'
    [IO.File]::WriteAllText($sbx.GitConfig, "[user]`n`tname = Teste`n`temail = teste@example.invalid`n[init]`n`tdefaultBranch = main`n")
    $antes = $env:GIT_CONFIG_GLOBAL
    $env:GIT_CONFIG_GLOBAL = $sbx.GitConfig
    try {
        Invoke-GitSbx $base init -q --bare $sbx.Origin | Out-Null
        Invoke-GitSbx $sbx.Mem init -q -b main | Out-Null
        Invoke-GitSbx $sbx.Mem add -- . | Out-Null
        Invoke-GitSbx $sbx.Mem commit -q -m inicial | Out-Null
        Invoke-GitSbx $sbx.Mem remote add origin $sbx.Origin | Out-Null
        Invoke-GitSbx $sbx.Mem push -q -u origin main | Out-Null
        Invoke-GitSbx $sbx.Raiz init -q -b main | Out-Null
        Invoke-GitSbx $sbx.Raiz remote add origin (($sbx.Raiz -replace '\\', '/') + '.git') | Out-Null
    } finally { $env:GIT_CONFIG_GLOBAL = $antes }
    $shim = @"
`$marca = Join-Path `$PSScriptRoot 'disparou'
if (-not (Test-Path `$marca)) {
    [IO.File]::WriteAllText(`$marca, 'x')
    if (`$env:SBX_PENDENTE) { [IO.File]::WriteAllText(`$env:SBX_PENDENTE, 'x') }
}
Add-Content -Path (Join-Path `$PSScriptRoot 'chamadas.txt') -Value (`$args -join ' ')
& '$($script:gitReal)' @args
"@
    [IO.File]::WriteAllText((Join-Path $sbx.Bin 'git.ps1'), $shim)
    return $sbx
}

function Invoke-SyncSandbox {
    param($sbx, [string[]]$argumentos = @(), [switch]$ComShim, [string]$Script = 'sync.ps1')
    $antes = @{ USERPROFILE = $env:USERPROFILE; GIT_CONFIG_GLOBAL = $env:GIT_CONFIG_GLOBAL; PATH = $env:PATH; PSModuleAnalysisCachePath = $env:PSModuleAnalysisCachePath }
    $env:USERPROFILE = $sbx.Home
    $env:PSModuleAnalysisCachePath = Join-Path $sbx.Base 'cache-powershell'
    $env:GIT_CONFIG_GLOBAL = $sbx.GitConfig
    if ($ComShim) { $env:PATH = "$($sbx.Bin);$env:PATH" }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $sbx.Raiz $Script) @argumentos 2>&1
        $ec = $LASTEXITCODE
        $ErrorActionPreference = $prev
    } finally {
        foreach ($k in $antes.Keys) { Set-Item "env:$k" $antes[$k] }
    }
    return @{ Saida = (@($out) | ForEach-Object { "$_" }) -join "`n"; Ec = $ec; Ms = $sw.ElapsedMilliseconds }
}

function Copy-Scripts {
    param($sbx, [string[]]$nomes)
    foreach ($f in $nomes) { Copy-Item (Join-Path $script:repoReal $f) (Join-Path $sbx.Raiz $f) -Force }
}

function Get-Sources($sbx) { return (Get-Content (Join-Path $sbx.Raiz 'sources.json') -Raw -Encoding UTF8 | ConvertFrom-Json) }
function Get-CommitsOrigin($sbx) { return [int](Invoke-GitSbx $sbx.Origin rev-list --count main) }
function Get-NoOrigin($sbx, $arquivo) { try { return (Invoke-GitSbx $sbx.Origin show "main:$arquivo") -join "`n" } catch { return '' } }
function Test-PushPassa($sbx) { try { $null = Invoke-GitSbx $sbx.Mem push --dry-run origin main; return $true } catch { return $false } }

function Get-SyncLog {
    param($sbx)
    $f = Join-Path $sbx.Logs 'sync.log'
    if (Test-Path $f) { return @(Get-Content $f) }
    return @()
}

function Get-ChamadasGit {
    param($sbx)
    $f = Join-Path $sbx.Bin 'chamadas.txt'
    if (Test-Path $f) { return @(Get-Content $f) }
    return @()
}

function Reset-ShimSandbox {
    param($sbx)
    Remove-Item (Join-Path $sbx.Bin 'chamadas.txt'), (Join-Path $sbx.Bin 'disparou') -Force -ErrorAction SilentlyContinue
}

function Get-NomeTrava {
    param($sbx)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sbx.Raiz.ToLowerInvariant()))).Replace('-', '').Substring(0, 16)
    return "Local\capybara-sync-$hash"
}

function Remove-SyncSandbox {
    param($sbx)
    if ($sbx -and (Test-Path $sbx.Base)) { cmd /c rmdir /s /q "$($sbx.Base)" 2>$null }
}
