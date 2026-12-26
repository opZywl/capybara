# lib-command-discovery.ps1 - Descoberta global segura dos comandos Capybara no PowerShell.

$capybaraShimMarker = 'capybara-command-shim'
$capybaraUtf8NoBom = [System.Text.UTF8Encoding]::new($false)

function Get-CapybaraCommandNames($RepoRoot) {
    if (-not (Test-Path $RepoRoot)) { return @() }
    return @(Get-ChildItem -LiteralPath $RepoRoot -File -Filter '*.cmd' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '^(test-|.*\.bak)' } |
        Sort-Object Name |
        Select-Object -ExpandProperty Name)
}

function Split-CapybaraPath($PathValue) {
    if (-not $PathValue) { return @() }
    return @($PathValue -split ';' | ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ })
}

function Test-CapybaraSafePathEntry($PathValue) {
    if (-not $PathValue) { return $false }
    $trimmed = $PathValue.Trim().Trim('"')
    if (-not $trimmed -or $trimmed -eq '.') { return $false }
    if ($trimmed -match '^\.[\\/]*$') { return $false }
    return $true
}

function Test-CapybaraPathContains($PathValue, $TargetPath) {
    if (-not (Test-CapybaraSafePathEntry $TargetPath)) { return $false }
    $targetFull = [System.IO.Path]::GetFullPath($TargetPath).TrimEnd('\')
    foreach ($entry in Split-CapybaraPath $PathValue) {
        if (-not (Test-CapybaraSafePathEntry $entry)) { continue }
        try {
            $entryFull = [System.IO.Path]::GetFullPath($entry).TrimEnd('\')
            if ([string]::Equals($entryFull, $targetFull, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        } catch {}
    }
    return $false
}

function Add-CapybaraPathToProcess($PathToAdd) {
    if (-not (Test-CapybaraSafePathEntry $PathToAdd)) { return $false }
    if (Test-CapybaraPathContains $env:Path $PathToAdd) { return $false }
    $env:Path = if ($env:Path) { "$env:Path;$PathToAdd" } else { $PathToAdd }
    return $true
}

function Add-CapybaraPathToUser($PathToAdd, [switch]$DryRun) {
    if (-not (Test-CapybaraSafePathEntry $PathToAdd)) {
        return [PSCustomObject]@{ Added = $false; Reason = 'unsafe-path' }
    }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (Test-CapybaraPathContains $userPath $PathToAdd) {
        Add-CapybaraPathToProcess $PathToAdd | Out-Null
        return [PSCustomObject]@{ Added = $false; Reason = 'already-present' }
    }
    if (-not $DryRun) {
        $newPath = if ($userPath) { "$userPath;$PathToAdd" } else { $PathToAdd }
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        Add-CapybaraPathToProcess $PathToAdd | Out-Null
    }
    return [PSCustomObject]@{ Added = $true; Reason = 'added' }
}

function Get-CapybaraPreferredShimDir {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $allPath = "$env:Path;$userPath"
    $candidates = @()
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps') }
    if ($env:USERPROFILE) { $candidates += (Join-Path $env:USERPROFILE 'bin') }

    foreach ($candidate in $candidates) {
        if (-not (Test-CapybaraSafePathEntry $candidate)) { continue }
        if ((Test-Path $candidate) -and (Test-CapybaraPathContains $allPath $candidate)) { return $candidate }
    }
    foreach ($candidate in $candidates) {
        if (-not (Test-CapybaraSafePathEntry $candidate)) { continue }
        if (Test-Path $candidate) { return $candidate }
    }
    return $null
}

function New-CapybaraCommandShimContent($LauncherPath) {
    return (@(
        '@echo off',
        "REM $capybaraShimMarker",
        "REM source: $LauncherPath",
        "call `"$LauncherPath`" %*"
    ) -join "`r`n") + "`r`n"
}

function Test-CapybaraShimOwned($Path) {
    if (-not (Test-Path $Path)) { return $false }
    try {
        $head = Get-Content -LiteralPath $Path -TotalCount 5 -ErrorAction Stop
        return (@($head) -match [regex]::Escape($capybaraShimMarker)).Count -gt 0
    } catch {
        return $false
    }
}

function Install-CapybaraCommandDiscovery {
    param(
        [string]$RepoRoot,
        [string]$ShimDir,
        [switch]$DryRun
    )

    if (-not $RepoRoot) { $RepoRoot = $PSScriptRoot }
    $repoFull = (Resolve-Path $RepoRoot).Path.TrimEnd('\')
    $commandNames = Get-CapybaraCommandNames $repoFull
    $pathResult = Add-CapybaraPathToUser $repoFull -DryRun:$DryRun

    if (-not $ShimDir) { $ShimDir = Get-CapybaraPreferredShimDir }
    $shimWritten = 0
    $shimSkipped = 0
    $shimWarnings = @()

    if ($ShimDir) {
        if (-not $DryRun -and -not (Test-Path $ShimDir)) { New-Item -ItemType Directory -Force -Path $ShimDir | Out-Null }
        if (-not (Test-CapybaraPathContains $env:Path $ShimDir)) {
            Add-CapybaraPathToProcess $ShimDir | Out-Null
        }

        foreach ($name in $commandNames) {
            $launcher = Join-Path $repoFull $name
            $shim = Join-Path $ShimDir $name
            $samePath = [string]::Equals(([System.IO.Path]::GetFullPath($launcher)), ([System.IO.Path]::GetFullPath($shim)), [StringComparison]::OrdinalIgnoreCase)
            if ($samePath) { $shimSkipped++; continue }
            if ((Test-Path $shim) -and -not (Test-CapybaraShimOwned $shim)) {
                $shimSkipped++
                $shimWarnings += "shim existente nao-Capybara preservado: $shim"
                continue
            }
            if ($repoFull -match '[^\x20-\x7E]|[%^]') {
                if (-not $DryRun -and (Test-Path $shim)) { Remove-Item -LiteralPath $shim -Force }
                $shimSkipped++
                continue
            }
            if (-not $DryRun) {
                [System.IO.File]::WriteAllText($shim, (New-CapybaraCommandShimContent $launcher), $capybaraUtf8NoBom)
            }
            $shimWritten++
        }
    } else {
        $shimWarnings += 'nenhum diretorio de shim encontrado; PATH do usuario vale no proximo terminal'
    }

    return [PSCustomObject]@{
        RepoRoot = $repoFull
        CommandCount = $commandNames.Count
        UserPathAdded = [bool]$pathResult.Added
        UserPathReason = $pathResult.Reason
        ShimDir = $ShimDir
        ShimWritten = $shimWritten
        ShimSkipped = $shimSkipped
        Warnings = $shimWarnings
    }
}

function Uninstall-CapybaraCommandShims {
    param(
        [string]$RepoRoot,
        [string]$ShimDir,
        [switch]$DryRun
    )

    if (-not $RepoRoot) { $RepoRoot = $PSScriptRoot }
    $repoFull = (Resolve-Path $RepoRoot).Path.TrimEnd('\')
    if (-not $ShimDir) { $ShimDir = Get-CapybaraPreferredShimDir }
    if (-not $ShimDir -or -not (Test-Path $ShimDir)) {
        return [PSCustomObject]@{ Removed = 0; ShimDir = $ShimDir }
    }

    $removed = 0
    foreach ($name in Get-CapybaraCommandNames $repoFull) {
        $shim = Join-Path $ShimDir $name
        if ((Test-Path $shim) -and (Test-CapybaraShimOwned $shim)) {
            if (-not $DryRun) { Remove-Item -LiteralPath $shim -Force }
            $removed++
        }
    }
    return [PSCustomObject]@{ Removed = $removed; ShimDir = $ShimDir }
}
