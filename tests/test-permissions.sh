#!/usr/bin/env bash
# test-permissions.sh - permissions.sh em uma pasta de usuario de mentira: o que ja estava la continua igual

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"
. "$REPO_ROOT/lib-paths.sh"
pede_python || exit 1

SETTINGS="$FHOME/.claude/settings.json"
CASA="$FHOME"
[[ -z "$NO_WINDOWS" ]] || CASA="$(cygpath -w "$FHOME")"
mkdir -p "$FHOME/.claude"

permissoes() {
    OUT="$(HOME="$FHOME" USERPROFILE="$CASA" bash "$REPO_ROOT/permissions.sh" "$1" 2>&1)"
    EC=$?
}

confere() {
    "$PYTHON_DAQUI" -c "import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
sys.exit(0 if ($1) else 1)" "$SETTINGS"
}

printf '%s\n' '{ "model": "opus", "permissions": { "allow": ["Bash(git:*)"] }, "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "echo olá" } ] } ] } }' > "$SETTINGS"
HOOKS="d['hooks'] == {'SessionStart': [{'hooks': [{'type': 'command', 'command': 'echo ol\u00e1'}]}]} and d['model'] == 'opus'"

permissoes status
check "status nao muda nada (ec $EC)" test "$EC $(cd "$FHOME/.claude" && ls settings.json*)" = "0 settings.json"
permissoes grant-all
check "grant-all desliga os pedidos (ec $EC)" confere "d['permissions']['defaultMode'] == 'bypassPermissions' and {'Bash(git:*)', 'Bash(*)'} <= set(d['permissions']['allow'])"
check 'e o resto do arquivo continua igual' confere "$HOOKS"
check 'com uma copia do arquivo de antes' test -n "$(grep -l '"allow": \["Bash(git:\*)"\]' "$FHOME"/.claude/settings.json.bak-*)"
permissoes revoke
check "revoke volta a pedir (ec $EC)" confere "d['permissions']['defaultMode'] == 'default' and not [r for r in d['permissions']['allow'] if r.endswith('(*)')] and $HOOKS"

rm "$FHOME"/.claude/settings.json.bak-*
printf '{\n  // comentario meu\n  "model": "opus"\n}\n' > "$SETTINGS"
ANTES="$(cat "$SETTINGS")"
for comando in status grant-all revoke; do
    permissoes "$comando"
    check "settings que nao da para ler: $comando deixa como esta" test "$(cat "$SETTINGS")$(cd "$FHOME/.claude" && ls settings.json*)" = "${ANTES}settings.json" -a -n "$(grep 'Nao consegui ler' <<< "$OUT")"
done
check "e o revoke avisa que falhou (ec $EC)" test "$EC" -ne 0

fim_da_suite test-permissions-sh
