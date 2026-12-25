# test-pre-commit.ps1 - Roda tests\test-pre-commit.sh no bash do Git for Windows (o mesmo que roda o hook)
# Roda via tests\run-all.cmd

$bash = $null
$execPath = (& git --exec-path 2>$null)
if ($execPath) {
    $raiz = $execPath -replace '/', '\'
    for ($i = 0; $i -lt 4 -and $raiz -and -not $bash; $i++) {
        foreach ($c in @('bin\bash.exe', 'usr\bin\bash.exe')) {
            $p = Join-Path $raiz $c
            if (Test-Path $p) { $bash = $p; break }
        }
        $raiz = Split-Path $raiz -Parent
    }
}
if (-not $bash) {
    Write-Host "[test-pre-commit] ERRO: bash do Git for Windows nao encontrado" -ForegroundColor Red
    exit 1
}

& $bash ((Join-Path $PSScriptRoot 'test-pre-commit.sh') -replace '\\', '/')
exit $LASTEXITCODE
