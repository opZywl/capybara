#!/usr/bin/env bash
# renew.sh - Aquece as contas do claude-swap (versao bash)
#
# Faz uma chamada minima em cada conta so pra:
#   - iniciar a janela de 5h (que so comeca a contar na primeira interacao)
#   - exercitar o refresh do OAuth e revelar conta com login vencido
#
# AVISO: so a conta ATIVA e aquecida, e falando com o `claude` direto.
#
# A versao anterior usava `cswap run` em todas. Isso DERRUBA o login delas: o
# claude rotaciona a familia de tokens dentro do perfil isolado e nada
# sincroniza de volta pro cofre, entao o `cswap switch` passa a gravar uma
# geracao ja consumida -> 401 pra sempre.
set -uo pipefail

FORCE=0
DRY=0
INCLUDE_DISABLED=0
QUIET=0
ONLY=""
MODEL="haiku"
STAGGER=0

uso() {
    cat <<'EOF'
renew - aquece as contas do claude-swap

  --force              aquece todas, mesmo as que ja estao no ar
  --dry-run            mostra o que faria, sem gastar nada
  --only <num|email>   so uma conta
  --include-disabled   inclui as que estao fora da rotacao
  --model <nome>       modelo da chamada (padrao: haiku)
  --stagger <seg>      pausa entre contas, desencontra os resets
  --quiet              so o resumo final (pra agendador/hook)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force)            FORCE=1 ;;
        --dry-run)          DRY=1 ;;
        --include-disabled) INCLUDE_DISABLED=1 ;;
        --quiet)            QUIET=1 ;;
        --only)             ONLY="${2:-}"; shift ;;
        --model)            MODEL="${2:-haiku}"; shift ;;
        --stagger)          STAGGER="${2:-0}"; shift ;;
        -h|--help)          uso; exit 0 ;;
        *) echo "[X] Flag desconhecida: $1"; echo "    Use --help pra ver as opcoes."; exit 1 ;;
    esac
    shift
done

if [[ -t 1 ]]; then
    VERDE=$'\033[32m'; VERM=$'\033[31m'; AMAR=$'\033[33m'; CINZA=$'\033[90m'; CIANO=$'\033[36m'; ZERO=$'\033[0m'
else
    VERDE=""; VERM=""; AMAR=""; CINZA=""; CIANO=""; ZERO=""
fi
diz() { [[ $QUIET -eq 1 ]] || echo -e "$@"; }

diz "${CIANO}Aquecimento das contas Claude${ZERO}"
diz "${CINZA}-----------------------------${ZERO}"

# ---------- pre-flight ----------
command -v cswap >/dev/null 2>&1 || {
    echo "${VERM}[X] 'cswap' nao encontrado no PATH.${ZERO}"
    echo "    Instale com: bash capybara.sh"
    exit 1
}
command -v claude >/dev/null 2>&1 || {
    echo "${VERM}[X] 'claude' (Claude Code CLI) nao encontrado no PATH.${ZERO}"
    echo "    Sem ele nao ha como fazer a chamada que inicia a janela."
    exit 1
}
command -v python3 >/dev/null 2>&1 || command -v python >/dev/null 2>&1 || {
    echo "${VERM}[X] python nao encontrado - preciso dele pra ler o JSON do cswap.${ZERO}"
    exit 1
}
PY=$(command -v python3 || command -v python)
diz "${CINZA}[ok] cswap  -> $(command -v cswap)${ZERO}"
diz "${CINZA}[ok] claude -> $(command -v claude)${ZERO}"

# O `cswap run` recusa rodar com CLAUDE_CONFIG_DIR ja setado, e a chave de API
# faria o claude ignorar o login OAuth da conta que a gente quer aquecer.
unset CLAUDE_CONFIG_DIR ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN 2>/dev/null || true

SEQ="$HOME/.claude-swap-backup/sequence.json"
if [[ "$(uname -s)" == Linux ]]; then
    case "${XDG_DATA_HOME:-}" in
        /*) SEQ="$XDG_DATA_HOME/claude-swap/sequence.json" ;;
        *) SEQ="$HOME/.local/share/claude-swap/sequence.json" ;;
    esac
fi

JSON="$(cswap list --json 2>/dev/null)"
if [[ -z "$JSON" ]]; then
    echo "${VERM}[X] Nao consegui ler as contas do cswap.${ZERO}"
    echo "    Confira com: cswap list"
    exit 1
fi

# numero|apelido|email|pct|temReset  (uma linha por conta alvo)
LINHAS="$(CSWAP_JSON="$JSON" "$PY" - "$SEQ" "$INCLUDE_DISABLED" "$ONLY" <<'PYEOF'
import json,sys,os
seq_path, inc, only = sys.argv[1], sys.argv[2] == '1', (sys.argv[3] or '').lower()
# o JSON vem por env: `python -` ja usa o stdin pro proprio script
d = json.loads(os.environ['CSWAP_JSON'])
fora = set()
try:
    seq = json.load(open(seq_path, encoding='utf-8'))
    rot = set(int(x) for x in (seq.get('sequence') or []))
    fora = set(int(k) for k in (seq.get('accounts') or {})) - rot
except Exception:
    pass
print('ATIVA=%s' % d.get('activeAccountNumber'))
for a in d.get('accounts', []):
    n = a['number']
    if not inc and n in fora:
        continue
    if only and only not in (str(n), str(a.get('email','')).lower(), str(a.get('alias') or '').lower()):
        continue
    f = (a.get('usage') or {}).get('fiveHour') or {}
    pct = f.get('pct')
    print('%s|%s|%s|%s|%s' % (n, a.get('alias') or '', a.get('email') or '',
                              '--' if pct is None else '%d%%' % round(pct),
                              '1' if f.get('resetsAt') else '0'))
PYEOF
)"

ATIVA_ANTES="$(sed -n 's/^ATIVA=//p' <<<"$LINHAS")"
ALVOS="$(grep -v '^ATIVA=' <<<"$LINHAS")"
if [[ -z "$ALVOS" ]]; then
    echo "${VERM}[X] Nenhuma conta alvo${ONLY:+ para '$ONLY'}.${ZERO}"
    exit 1
fi

# So a conta ativa: ver o AVISO no topo. Aquecer as outras exigiria `cswap run`.
FORA="$(awk -F'|' -v a="$ATIVA_ANTES" '$1!=a{printf "%s ", $1}' <<<"$ALVOS")"
ALVOS="$(awk -F'|' -v a="$ATIVA_ANTES" '$1==a' <<<"$ALVOS")"
if [[ -z "$ALVOS" ]]; then
    echo "A conta ativa nao esta entre os alvos - nada a aquecer."
    exit 0
fi
[[ -n "$FORA" ]] && diz "${CINZA}Fora do alvo (so a ativa e segura): $FORA${ZERO}"
TOTAL="$(wc -l <<<"$ALVOS" | tr -d ' ')"
diz ""
diz "${CINZA}Conta ativa agora: $ATIVA_ANTES (ela NAO vai mudar)${ZERO}"
diz "${CINZA}Alvos: $TOTAL conta(s) - modelo '$MODEL'$([[ $DRY -eq 1 ]] && echo ' - SIMULACAO')${ZERO}"

# ---------- aquecimento ----------
FEITAS=0
FALHAS=0
declare -a MOTIVOS=()
i=0
while IFS='|' read -r num apelido email pct temreset; do
    [[ -z "$num" ]] && continue
    i=$((i + 1))
    nome="$num ($([[ -n "$apelido" ]] && echo "$apelido" || echo "$email"))"

    # pct nao serve de sinal: uma chamada curta continua marcando 0%. Quem diz
    # se a janela esta rodando e o resets_at.
    if [[ "$temreset" == "1" && $FORCE -eq 0 ]]; then
        diz "${CINZA}  [-] $(printf '%-28s' "$nome") ja no ar ($pct)${ZERO}"
        continue
    fi
    if [[ $DRY -eq 1 ]]; then
        diz "${AMAR}  [~] $(printf '%-28s' "$nome") aqueceria${ZERO}"
        continue
    fi

    t0=$(date +%s)
    # `claude` direto no login vivo. NUNCA `cswap run` - ver o AVISO no topo.
    saida="$(claude -p "ok" --model "$MODEL" 2>&1)"
    rc=$?
    seg=$(($(date +%s) - t0))

    if [[ $rc -eq 0 ]]; then
        FEITAS=$((FEITAS + 1))
        diz "${VERDE}  [ok] $(printf '%-28s' "$nome") ${seg}s${ZERO}"
    else
        FALHAS=$((FALHAS + 1))
        motivo="$(grep -v '^Launching Account-' <<<"$saida" | grep -v '^[[:space:]]*$' | head -1)"
        [[ -z "$motivo" ]] && motivo="codigo $rc"
        MOTIVOS+=("$nome: $motivo")
        echo "${VERM}  [X] $(printf '%-28s' "$nome") $motivo${ZERO}"
    fi

    if [[ $STAGGER -gt 0 && $i -lt $TOTAL ]]; then
        diz "${CINZA}       aguardando ${STAGGER}s antes da proxima...${ZERO}"
        sleep "$STAGGER"
    fi
done <<<"$ALVOS"

# ---------- verificacao ----------
DEPOIS="$(cswap list --json 2>/dev/null)"
ATIVA_DEPOIS="$("$PY" -c "import json,sys; print(json.load(sys.stdin).get('activeAccountNumber'))" <<<"$DEPOIS" 2>/dev/null)"
FRIAS="$("$PY" -c "
import json,sys
d=json.load(sys.stdin)
print(sum(1 for a in d.get('accounts',[]) if not ((a.get('usage') or {}).get('fiveHour') or {}).get('resetsAt')))
" <<<"$DEPOIS" 2>/dev/null)"
NCONTAS="$("$PY" -c "import json,sys; print(len(json.load(sys.stdin).get('accounts',[])))" <<<"$DEPOIS" 2>/dev/null)"

echo ""
# A conta ativa nao pode ter mudado. Se mudou, o isolamento do `cswap run`
# falhou e isso e um problema de verdade, nao um detalhe.
if [[ -n "$ATIVA_DEPOIS" && "$ATIVA_DEPOIS" != "$ATIVA_ANTES" ]]; then
    echo "${VERM}[!] A conta ativa mudou de $ATIVA_ANTES para $ATIVA_DEPOIS - isso nao deveria acontecer.${ZERO}"
    echo "    Rode: cswap switch $ATIVA_ANTES"
else
    diz "${VERDE}Conta ativa intacta: $ATIVA_ANTES${ZERO}"
fi

if [[ $DRY -eq 1 ]]; then
    echo "${AMAR}Simulacao concluida - nada foi gasto.${ZERO}"
    exit 0
fi
if [[ $FALHAS -gt 0 ]]; then
    echo "${VERM}$FEITAS aquecida(s), $FALHAS falhou/falharam.${ZERO}"
    for m in "${MOTIVOS[@]}"; do echo "  $m"; done
    echo "Conta que nao aquece nao vai servir na hora do aperto."
    echo "  login vencido    -> cswap switch <num>  e refaca o login"
    echo "  org sem acesso   -> tire da rotacao: cswap disable <num>"
    exit 1
fi
echo "${VERDE}$FEITAS conta(s) aquecida(s). Janelas de 5h no ar: $((NCONTAS - FRIAS))/$NCONTAS.${ZERO}"
exit 0
