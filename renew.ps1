# renew.ps1 - Aquece as contas do claude-swap
#
# Faz uma chamada minima em cada conta so pra:
#   - iniciar a janela de 5h (que so comeca a contar na primeira interacao)
#   - exercitar o refresh do OAuth e revelar conta com login vencido
#
# AVISO: so a conta ATIVA e aquecida, e falando com o `claude` direto.
#
# A versao anterior usava `cswap run` em todas as contas. Isso DERRUBA o login
# delas: o `cswap run` roda o claude num CLAUDE_CONFIG_DIR isolado, o claude
# rotaciona a familia de tokens la dentro e nada sincroniza de volta pro cofre
# (o proprio cswap documenta isso em session.py). O `cswap switch` grava no
# login vivo a credencial do cofre, que virou geracao consumida -> 401 pra
# sempre. A conta parece viva na lista e morre quando voce troca pra ela.
#
# Use --diagnostico pra ver quais contas estao nesse estado e como recuperar.
#
# Uso:
#   .\renew.cmd                     aquece so as contas com a janela parada
#   .\renew.cmd --force             aquece todas, mesmo as que ja estao no ar
#   .\renew.cmd --dry-run           mostra o que faria, sem gastar nada
#   .\renew.cmd --only 3            so a conta 3 (aceita numero, email ou apelido)
#   .\renew.cmd --include-disabled  inclui as fora da rotacao
#   .\renew.cmd --model sonnet      troca o modelo da chamada (padrao: haiku)
#   .\renew.cmd --stagger 60        pausa entre contas, pra desencontrar os resets
#   .\renew.cmd --quiet             so o resumo final (pra agendador/hook)

param([Parameter(ValueFromRemainingArguments = $true)] [string[]]$Argumentos)

$ErrorActionPreference = 'Stop'

# Parsing na mao: com param() tipado o PowerShell rejeita --kebab antes de a
# gente ver, e o resto do repo usa esse estilo de flag.
$Force = $false
$DryRun = $false
$IncludeDisabled = $false
$Quiet = $false
$Diag = $false
$Only = $null
$Model = 'haiku'
$Stagger = 0

for ($k = 0; $k -lt $Argumentos.Count; $k++) {
    $a = "$($Argumentos[$k])"
    switch -Regex ($a) {
        '^--?force$'            { $Force = $true; continue }
        '^--?dry-run$'          { $DryRun = $true; continue }
        '^--?include-disabled$' { $IncludeDisabled = $true; continue }
        '^--?quiet$'            { $Quiet = $true; continue }
        '^--?diagnostico$'      { $Diag = $true; continue }
        '^--?help$|^-h$'        { $MostraAjuda = $true; continue }
        '^--?only$'             { $k++; $Only = "$($Argumentos[$k])"; continue }
        '^--?model$'            { $k++; $Model = "$($Argumentos[$k])"; continue }
        '^--?stagger$'          { $k++; $Stagger = [int]"$($Argumentos[$k])"; continue }
        default {
            if ($a -match '^-') {
                Write-Host "[X] Flag desconhecida: $a" -ForegroundColor Red
                Write-Host "    Use --help pra ver as opcoes." -ForegroundColor DarkGray
                exit 1
            }
        }
    }
}

if ($MostraAjuda) {
    Write-Host @'
renew - aquece as contas do claude-swap

  --force              aquece todas, mesmo as que ja estao no ar
  --dry-run            mostra o que faria, sem gastar nada
  --only <num|email>   so uma conta
  --include-disabled   inclui as que estao fora da rotacao
  --model <nome>       modelo da chamada (padrao: haiku)
  --stagger <seg>      pausa entre contas, desencontra os resets
  --quiet              so o resumo final (pra agendador/hook)
  --diagnostico        lista contas com o cofre envenenado e como recuperar
'@
    exit 0
}

function Diz($texto, $cor = 'Gray') {
    if (-not $Quiet) { Write-Host $texto -ForegroundColor $cor }
}
function Titulo($texto) {
    if (-not $Quiet) {
        Write-Host ""
        Write-Host $texto -ForegroundColor Cyan
        Write-Host ("-" * $texto.Length) -ForegroundColor DarkGray
    }
}

Titulo "Aquecimento das contas Claude"

# ---------- pre-flight ----------
$cswap = (Get-Command cswap -ErrorAction SilentlyContinue)
if (-not $cswap) { $cswap = (Get-Command cswap.exe -ErrorAction SilentlyContinue) }
if (-not $cswap) {
    Write-Host "[X] 'cswap' nao encontrado no PATH." -ForegroundColor Red
    Write-Host "    Instale com: pipx install claude-swap   (ou rode .\bootstrap.cmd)" -ForegroundColor DarkGray
    exit 1
}
$claude = (Get-Command claude -ErrorAction SilentlyContinue)
if (-not $claude) { $claude = (Get-Command claude.cmd -ErrorAction SilentlyContinue) }
if (-not $claude) {
    Write-Host "[X] 'claude' (Claude Code CLI) nao encontrado no PATH." -ForegroundColor Red
    Write-Host "    Sem ele nao ha como fazer a chamada que inicia a janela." -ForegroundColor DarkGray
    exit 1
}
Diz "[ok] cswap  -> $($cswap.Source)" DarkGray
Diz "[ok] claude -> $($claude.Source)" DarkGray

# O `cswap run` recusa rodar com CLAUDE_CONFIG_DIR ja setado, e a chave de API
# faria o claude ignorar o login OAuth da conta que a gente quer aquecer.
$envSalvo = @{}
foreach ($v in 'CLAUDE_CONFIG_DIR', 'ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN') {
    $envSalvo[$v] = [Environment]::GetEnvironmentVariable($v)
    if ($envSalvo[$v]) {
        Diz "[..] $v estava setada nesta shell, ignorando durante o aquecimento" DarkYellow
        Remove-Item "env:$v" -ErrorAction SilentlyContinue
    }
}

function Le-Contas {
    $raw = & cswap list --json 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $raw) { return $null }
    try { return ($raw | ConvertFrom-Json) } catch { return $null }
}

$antes = Le-Contas
if (-not $antes -or -not $antes.accounts) {
    Write-Host "[X] Nao consegui ler as contas do cswap." -ForegroundColor Red
    Write-Host "    Confira com: cswap list" -ForegroundColor DarkGray
    exit 1
}

# 'disabled' nao vem no JSON; quem esta fora da rotacao e quem nao aparece na
# sequencia, entao a leitura vem do sequence.json do proprio cswap.
$foraDaRotacao = @()
$seqPath = Join-Path $env:USERPROFILE ".claude-swap-backup\sequence.json"
if ($env:XDG_DATA_HOME -and (Test-Path (Join-Path $env:XDG_DATA_HOME "claude-swap\sequence.json"))) {
    $seqPath = Join-Path $env:XDG_DATA_HOME "claude-swap\sequence.json"
}
if (Test-Path $seqPath) {
    try {
        $seq = Get-Content $seqPath -Raw | ConvertFrom-Json
        $naRotacao = @($seq.sequence)
        foreach ($p in $seq.accounts.PSObject.Properties) {
            if ($naRotacao -notcontains [int]$p.Name) { $foraDaRotacao += [int]$p.Name }
        }
    } catch {}
}

$ativaAntes = $antes.activeAccountNumber
$alvos = @($antes.accounts)
if (-not $IncludeDisabled) { $alvos = @($alvos | Where-Object { $foraDaRotacao -notcontains $_.number }) }
if ($Only) {
    $id = $Only.ToLower()
    $alvos = @($alvos | Where-Object {
        "$($_.number)" -eq $id -or "$($_.email)".ToLower() -eq $id -or "$($_.alias)".ToLower() -eq $id
    })
    if (-not $alvos.Count) {
        Write-Host "[X] Conta '$Only' nao encontrada." -ForegroundColor Red
        exit 1
    }
}

# Cofre envenenado: existe perfil de sessao com credencial mais nova que a do
# cofre. O cswap le o USO do perfil (a conta parece viva), mas o switch grava a
# do cofre - que ja foi invalidada pela rotacao.
$sessRoot = Join-Path $env:USERPROFILE ".claude-swap-backup\sessions"
$credRoot = Join-Path $env:USERPROFILE ".claude-swap-backup\credentials"
$envenenadas = @()
foreach ($c in $antes.accounts) {
    $slug = "$($c.number)-" + ($c.email -replace '@', '_')
    $sc = Join-Path $sessRoot "$slug\.credentials.json"
    $bc = Join-Path $credRoot ".creds-$($c.number)-$($c.email).enc"
    if ((Test-Path $sc) -and (Test-Path $bc)) {
        if ((Get-Item $sc).LastWriteTime -gt (Get-Item $bc).LastWriteTime) {
            $envenenadas += [pscustomobject]@{ Num = $c.number; Email = $c.email; Perfil = (Split-Path $sc) }
        }
    }
}

if ($Diag) {
    Titulo "Diagnostico do cofre"
    if (-not $envenenadas.Count) {
        Write-Host "Nenhuma conta com o cofre desatualizado." -ForegroundColor Green
    } else {
        Write-Host "$($envenenadas.Count) conta(s) com o cofre envenenado:" -ForegroundColor Red
        Write-Host "A lista mostra elas vivas (uso vem do perfil), mas o switch derruba o login." -ForegroundColor DarkGray
        foreach ($e in $envenenadas) {
            Write-Host ""
            Write-Host "  Conta $($e.Num) ($($e.Email))" -ForegroundColor Yellow
            Write-Host "  recuperar com:" -ForegroundColor DarkGray
            Write-Host "    `$env:CLAUDE_CONFIG_DIR='$($e.Perfil)'; cswap add --slot $($e.Num); Remove-Item env:CLAUDE_CONFIG_DIR" -ForegroundColor Gray
            Write-Host "  (isso marca a conta como ativa - troque de volta depois se precisar)" -ForegroundColor DarkGray
        }
    }
    exit 0
}

if ($envenenadas.Count) {
    Write-Host ""
    Write-Host "[!] $($envenenadas.Count) conta(s) com o cofre desatualizado - rode: renew.cmd --diagnostico" -ForegroundColor DarkYellow
}

# So a conta ativa: ver o AVISO no topo. Aquecer as outras exigiria `cswap run`,
# que invalida a credencial guardada delas.
$foraDoAlvo = @($alvos | Where-Object { -not $_.active })
$alvos = @($alvos | Where-Object { $_.active })
if ($foraDoAlvo.Count) {
    Diz ""
    Diz "Fora do alvo (so a ativa e segura): $(($foraDoAlvo | ForEach-Object { $_.number }) -join ', ')" DarkGray
}
if (-not $alvos.Count) {
    Write-Host ""
    Write-Host "A conta ativa nao esta entre os alvos - nada a aquecer." -ForegroundColor Yellow
    exit 0
}

Diz ""
Diz "Conta ativa agora: $ativaAntes (ela NAO vai mudar)" DarkGray
Diz "Alvos: $($alvos.Count) conta(s) - modelo '$Model'$(if($DryRun){' - SIMULACAO'})" DarkGray

# ---------- aquecimento ----------
$resultados = @()
$i = 0
foreach ($c in $alvos) {
    $i++
    $nome = if ($c.alias) { "$($c.number) ($($c.alias))" } else { "$($c.number) ($($c.email))" }
    $five = $c.usage.fiveHour
    # pct nao serve de sinal: uma chamada curta continua marcando 0%. Quem diz
    # se a janela esta rodando e o resets_at.
    $fria = (-not $five) -or (-not $five.resetsAt)
    $pctAntes = if ($five -and $null -ne $five.pct) { "$([math]::Round($five.pct))%" } else { "--" }

    if (-not $fria -and -not $Force) {
        Diz ("  [-] {0,-28} ja no ar  ({1}, reset {2})" -f $nome, $pctAntes, $five.clock) DarkGray
        $resultados += [pscustomobject]@{ Conta = $nome; Estado = 'ja no ar'; Antes = $pctAntes; Depois = $pctAntes; Reset = $five.clock; Ok = $true }
        continue
    }
    if ($DryRun) {
        Diz ("  [~] {0,-28} aqueceria" -f $nome) Yellow
        $resultados += [pscustomobject]@{ Conta = $nome; Estado = 'simulado'; Antes = $pctAntes; Depois = '--'; Reset = '--'; Ok = $true }
        continue
    }

    if (-not $Quiet) { Write-Host ("  [..] {0,-28} aquecendo..." -f $nome) -ForegroundColor DarkYellow -NoNewline }
    $t0 = Get-Date
    # A saida e capturada de proposito: quando falha, o motivo real (org sem
    # acesso, login vencido, quota estourada) so aparece aqui.
    # `claude` direto no login vivo. NUNCA `cswap run` - ver o AVISO no topo.
    $saida = (& claude -p "ok" --model $Model 2>&1 | Out-String)
    $ok = ($LASTEXITCODE -eq 0)
    $seg = [math]::Round(((Get-Date) - $t0).TotalSeconds, 1)

    $motivo = ''
    if (-not $ok) {
        $linhas = @($saida -split "`r?`n" | Where-Object { $_.Trim() -and $_ -notmatch '^Launching Account-' })
        if ($linhas.Count) { $motivo = $linhas[0].Trim() }
        if (-not $motivo) { $motivo = "codigo $LASTEXITCODE" }
    }

    if (-not $Quiet) { Write-Host "`r" -NoNewline }
    if ($ok) {
        Diz ("  [ok] {0,-28} {1}s" -f $nome, $seg) Green
    } else {
        Write-Host ("  [X] {0,-28} {1}" -f $nome, $motivo) -ForegroundColor Red
    }
    $resultados += [pscustomobject]@{ Conta = $nome; Estado = $(if ($ok) { 'aquecida' } else { 'falhou' }); Antes = $pctAntes; Depois = '--'; Reset = '--'; Ok = $ok; Motivo = $motivo }

    if ($Stagger -gt 0 -and $i -lt $alvos.Count) {
        Diz "       aguardando ${Stagger}s antes da proxima..." DarkGray
        Start-Sleep -Seconds $Stagger
    }
}

# ---------- verificacao ----------
$depois = Le-Contas
if ($depois -and $depois.accounts) {
    $mapa = @{}
    foreach ($a in $depois.accounts) { $mapa["$($a.number)"] = $a }
    foreach ($r in $resultados) {
        $num = ($r.Conta -split ' ')[0]
        $a = $mapa[$num]
        if ($a -and $a.usage.fiveHour) {
            $r.Depois = "$([math]::Round($a.usage.fiveHour.pct))%"
            $r.Reset = $a.usage.fiveHour.clock
        }
    }
}

Titulo "Resultado"
if (-not $Quiet) {
    $resultados | Format-Table -AutoSize Conta, Estado, @{N='5h antes';E={$_.Antes}}, @{N='5h depois';E={$_.Depois}}, @{N='reset';E={$_.Reset}}
}

# A conta ativa nao pode ter mudado. Se mudou, o isolamento do `cswap run`
# falhou e isso e um problema de verdade, nao um detalhe.
$ativaDepois = if ($depois) { $depois.activeAccountNumber } else { $ativaAntes }
if ($ativaDepois -ne $ativaAntes) {
    Write-Host "[!] A conta ativa mudou de $ativaAntes para $ativaDepois - isso nao deveria acontecer." -ForegroundColor Red
    Write-Host "    Rode: cswap switch $ativaAntes" -ForegroundColor DarkGray
} else {
    Diz "Conta ativa intacta: $ativaAntes" Green
}

foreach ($v in $envSalvo.Keys) {
    if ($envSalvo[$v]) { [Environment]::SetEnvironmentVariable($v, $envSalvo[$v], 'Process') }
}

$falhas = @($resultados | Where-Object { -not $_.Ok })
$feitas = @($resultados | Where-Object { $_.Estado -eq 'aquecida' })
$frias = @($depois.accounts | Where-Object { -not $_.usage.fiveHour -or -not $_.usage.fiveHour.resetsAt })

Write-Host ""
if ($falhas.Count) {
    Write-Host "$($feitas.Count) aquecida(s), $($falhas.Count) falhou/falharam." -ForegroundColor Red
    foreach ($f in $falhas) { Write-Host "  $($f.Conta): $($f.Motivo)" -ForegroundColor DarkGray }
    Write-Host "Conta que nao aquece nao vai servir na hora do aperto." -ForegroundColor DarkGray
    Write-Host "  login vencido    -> cswap switch <num>  e refaca o login" -ForegroundColor DarkGray
    Write-Host "  org sem acesso   -> tire da rotacao: cswap disable <num>" -ForegroundColor DarkGray
    exit 1
}
if ($DryRun) {
    Write-Host "Simulacao concluida - nada foi gasto." -ForegroundColor Yellow
    exit 0
}
Write-Host "$($feitas.Count) conta(s) aquecida(s). Janelas de 5h no ar: $($depois.accounts.Count - $frias.Count)/$($depois.accounts.Count)." -ForegroundColor Green
if ($frias.Count) {
    Write-Host "Ainda frias: $(($frias | ForEach-Object { $_.number }) -join ', ') - use --include-disabled se forem contas fora da rotacao." -ForegroundColor DarkGray
}
exit 0
