#!/usr/bin/env bash

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SBX="$(mktemp -d)"
trap 'rm -rf "$SBX"' EXIT
FALHAS=0

mkdir -p "$SBX/bin"
printf '%s\n' '#!/usr/bin/env bash' 'echo "$SISTEMA"' > "$SBX/bin/uname"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$SBX/bin/claude"
cat > "$SBX/bin/cswap" <<'FIM'
#!/usr/bin/env bash
echo '{"activeAccountNumber": 2, "accounts": [{"number": 1, "email": "zywl@exemplo.com"}, {"number": 2, "email": "lucas@exemplo.com"}]}'
FIM
chmod +x "$SBX"/bin/*

confere() {
    local nome="$1" sistema="$2" xdg="$3" pasta="$4" casa saida
    casa="$(mktemp -d "$SBX/casa-XXXXXX")"
    mkdir -p "$casa/$pasta"
    echo '{"activeAccountNumber": 2, "sequence": [1], "accounts": {"1": {}, "2": {}}}' > "$casa/$pasta/sequence.json"
    saida="$(HOME="$casa" XDG_DATA_HOME="${xdg/CASA/$casa}" SISTEMA="$sistema" PATH="$SBX/bin:$PATH" bash "$REPO_ROOT/renew.sh" --dry-run 2>&1)"
    if grep -q 'nada a aquecer' <<<"$saida"; then
        echo "  ok  $nome"
    else
        echo "  ERRO  $nome: nao leu a rotacao em $pasta"
        FALHAS=$((FALHAS + 1))
    fi
}

echo "[test-renew] conta fora da rotacao, achada na pasta que o cswap usa"
confere 'Linux' Linux '' .local/share/claude-swap
confere 'Linux com XDG_DATA_HOME' Linux CASA/dados dados/claude-swap
confere 'Linux com XDG_DATA_HOME relativo' Linux dados .local/share/claude-swap
confere 'macOS, mesmo com XDG_DATA_HOME' Darwin CASA/dados .claude-swap-backup
confere 'Git Bash, mesmo com XDG_DATA_HOME' MINGW64_NT-10.0 CASA/dados .claude-swap-backup

exit "$FALHAS"
