# snapshot.ps1 - Cria tag snapshot-YYYY-WW (ISO week) no capybara-memory + push.
#
# Util pra ter backups imutaveis semanais alem dos commits incrementais.
# Rodar manualmente (segunda de manha) ou agendar via Claude Code /schedule
# ou Windows Task Scheduler.
#
# Flags:
#   --force   substitui a tag se ja existe esta semana

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
if (-not $repoRoot) { $repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
. "$repoRoot\lib-paths.ps1"
$force = $args -contains '--force'

$bloqueio = Get-MemoriaBloqueio $repoRoot
if ($bloqueio) {
    Write-Host "Snapshot nao criado: $bloqueio" -ForegroundColor Yellow
    if (Test-MemoriaDesligada $repoRoot) { exit 0 }
    exit 1
}

$now = Get-Date
$cal = New-Object System.Globalization.GregorianCalendar
$week = $cal.GetWeekOfYear($now, [System.Globalization.CalendarWeekRule]::FirstFourDayWeek, [DayOfWeek]::Monday)
$year = $now.Year
$tagName = "snapshot-{0:D4}-W{1:D2}" -f $year, $week

Push-Location (Get-MemoryRepo $repoRoot)
try {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'

    $null = & git rev-parse "$tagName" 2>&1
    $existsEC = $LASTEXITCODE
    if ($existsEC -eq 0 -and -not $force) {
        Write-Host "Tag '$tagName' ja existe. Use --force pra recriar." -ForegroundColor Yellow
        $ErrorActionPreference = $prev
        exit 0
    }
    if ($existsEC -eq 0 -and $force) {
        Write-Host "Removendo tag existente '$tagName'..." -ForegroundColor Yellow
        & git tag -d $tagName 2>&1 | Out-Null
        & git push origin ":refs/tags/$tagName" 2>&1 | Out-Null
    }

    Write-Host "Criando tag '$tagName'..." -ForegroundColor Cyan
    $msg = "Snapshot semanal $year semana $week"
    $tagOut = & git tag -a $tagName -m $msg 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Falha ao criar tag:" -ForegroundColor Red
        $tagOut | ForEach-Object { Write-Host "  $_" }
        $ErrorActionPreference = $prev
        exit 1
    }

    Write-Host "Push da tag..." -ForegroundColor Cyan
    $pushOut = & git push origin $tagName 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Push da tag falhou (tag local mantida):" -ForegroundColor Yellow
        $pushOut | ForEach-Object { Write-Host "  $_" }
        $ErrorActionPreference = $prev
        exit 1
    }
    Write-Host "OK - snapshot $tagName criado e pushed." -ForegroundColor Green
    $ErrorActionPreference = $prev
} finally { Pop-Location }
