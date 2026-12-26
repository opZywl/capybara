#!/usr/bin/env bash
# pre-commit-ci.sh - Variante do pre-commit pra rodar no GitHub Actions.
# Escaneia TODOS os arquivos do repo (nao so staged) e detecta secrets.

set -uo pipefail

ALLOWLIST_PATTERNS=(
    "SETUP.md"
    "CLAUDE.md"
    "README.md"
    "hooks/README.md"
    "hooks/pre-commit"
    "hooks/pre-commit-ci.sh"
    ".github/workflows/validate.yml"
    "claude-swap/tests"
)

declare -A PATTERNS=(
    ["SSH_PRIV_KEY"]='-----BEGIN (RSA |OPENSSH |EC |DSA |ENCRYPTED )?PRIVATE KEY-----'
    ["SSH_PUB_BLOB"]='ssh-(rsa|ed25519|dss) [A-Za-z0-9+/]{50,}'
    ["OPENAI_KEY"]='\bsk-(proj-|svcacct-)?[A-Za-z0-9_-]{20,}'
    ["ANTHROPIC_KEY"]='\bsk-ant-(api|admin|sid)[A-Za-z0-9_-]{20,}'
    ["GH_TOKEN"]='\b(gh[pousr]_|github_pat_)[A-Za-z0-9_]{20,}'
    ["SLACK_TOKEN"]='\bxox[bpars]-[A-Za-z0-9-]{10,}'
    ["AWS_KEY_ID"]='\bAKIA[0-9A-Z]{16}'
    ["URL_CREDS"]='(postgres|postgresql|mongodb|mysql|redis|amqp|amqps)://[^/[:space:]]+:[^@[:space:]]+@'
    ["UUID_TOKEN"]='([?&]token=|ConvertTo-SecureString[^|]{0,12})[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
)

VIOLATIONS=0

PATHSPECS=(".")
for allowed in "${ALLOWLIST_PATTERNS[@]}"; do
    PATHSPECS+=(":(exclude)$allowed")
done

# Descarta falsos positivos conhecidos, olhando so o trecho que casou (-o):
# - URL_CREDS apontando pra banco local (localhost/127.0.0.1) com senha de dev
# - cabecalho de chave privada seguido de texto curto (placeholder em chat), nao de um corpo de chave
drop_false_positives() {
    local name="$1"
    case "$name" in
        URL_CREDS) grep -vE '@(localhost|127\.0\.0\.1|0\.0\.0\.0)([:/]|$)' ;;
        SSH_PRIV_KEY) awk '{ body = $0; sub(/.*PRIVATE KEY-----(\\n)?/, "", body); if (length(body) == 0 || length(body) >= 40) print }' ;;
        *) cat ;;
    esac
}

for name in "${!PATTERNS[@]}"; do
    pattern="${PATTERNS[$name]}"
    case "$name" in
        SSH_PRIV_KEY) grep_pattern="${pattern}(\\\\n)?[A-Za-z0-9+/=]*" ;;
        URL_CREDS) grep_pattern="${pattern}[^/[:space:]\"\\\\]*" ;;
        *) grep_pattern="$pattern" ;;
    esac
    match="$(git grep -nIoE --untracked --exclude-standard -- "$grep_pattern" -- "${PATHSPECS[@]}" 2>/dev/null | drop_false_positives "$name" | head -3 || true)"
    if [[ -n "$match" ]]; then
        echo ""
        echo "BLOQUEADO: ${name}"
        echo "$match" | sed 's/^/  /'
        VIOLATIONS=$((VIOLATIONS + 1))
    fi
done

if [[ "$VIOLATIONS" -gt 0 ]]; then
    echo ""
    echo "==============================================================="
    echo "CI secret scan: $VIOLATIONS violacao(oes) detectada(s)."
    echo "==============================================================="
    exit 1
fi

echo "CI secret scan: OK"
exit 0
