#!/usr/bin/env bash
# test-hooks.sh - O que os hooks de agente entregam pra cada programa, e o que o plugin registra

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

check() {
    local nome="$1"; shift
    if "$@"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $nome"; fi
}

base="$(mktemp -d "${TMPDIR:-/tmp}/capybara hooks ç XXXXXX")"
trap 'rm -rf "$base"' EXIT
raiz="${base}/capybara"
mkdir -p "${raiz}/skills/capybara-using-capybara"
cp -R "${REPO_ROOT}/agent-hooks" "${raiz}/agent-hooks"
cp "${REPO_ROOT}/skills/capybara-using-capybara/SKILL.md" "${raiz}/skills/capybara-using-capybara/"

inicio() {
    env -u CLAUDE_PLUGIN_ROOT -u CLAUDE_PROJECT_DIR -u CURSOR_PLUGIN_ROOT -u COPILOT_CLI "$@" sh -c "\"${raiz}/agent-hooks/run-hook.cmd\" session-start" 2>/dev/null
}

entrega() {
    local campo="$1"; shift
    inicio "$@" | python3 -c '
import json, sys
d = json.loads(sys.stdin.buffer.read().decode("utf-8"))
assert len(d) == 1
for parte in sys.argv[1].split("."):
    d = d[parte]
skill = open(sys.argv[2], encoding="utf-8", newline="").read().replace("\r\n", "\n").rstrip("\n")
assert skill in d.replace("\r\n", "\n")
assert "skills.\n\nBelow" in d
' "$campo" "${raiz}/skills/capybara-using-capybara/SKILL.md"
}

check "Claude Code, instalado por skills install" entrega hookSpecificOutput.additionalContext CLAUDE_PROJECT_DIR=/x
check "Claude Code, pelo plugin" entrega hookSpecificOutput.additionalContext CLAUDE_PLUGIN_ROOT=/x
check "Cursor" entrega additional_context CURSOR_PLUGIN_ROOT=/x CLAUDE_PROJECT_DIR=/x
check "Copilot CLI" entrega additionalContext COPILOT_CLI=1 CLAUDE_PLUGIN_ROOT=/x

rm "${raiz}/skills/capybara-using-capybara/SKILL.md"
check "sem a skill, nao escreve nada" test -z "$(inicio CLAUDE_PROJECT_DIR=/x)"

printf '@echo off\r\necho %%* > "%%~dp0rodou.txt"\r\n' > "${raiz}/sync.cmd"
printf '#!/usr/bin/env bash\necho "$*" > "$(dirname "$0")/rodou.txt"\n' > "${raiz}/sync.sh"
sh -c "bash \"${raiz}/agent-hooks/run-hook.cmd\" session-end" >/dev/null 2>&1
for _ in $(seq 50); do [[ -s "${raiz}/rodou.txt" ]] && break; sleep 0.1; done
check "fim de sessao: dispara o envio" grep -qs -e --background "${raiz}/rodou.txt"

check "plugin: registra os hooks de agent-hooks" python3 - "$REPO_ROOT" <<'PY'
import json, pathlib, re, sys
raiz = pathlib.Path(sys.argv[1])
le = lambda p: json.loads((raiz / p).read_text(encoding='utf-8'))
plugin = le('.claude-plugin/plugin.json')
ganchos = le(plugin['hooks'])
assert set(ganchos['hooks']) == {'SessionStart', 'SessionEnd'}
comandos = [h['command'] for e in ganchos['hooks'].values() for g in e for h in g['hooks']]
variaveis = {v for c in comandos for v in re.findall(r'\$\{(\w+)\}', c)}
assert variaveis == {'CLAUDE_PLUGIN_ROOT'}, variaveis
for c in comandos:
    caminho, nome = re.fullmatch(r'bash "\$\{CLAUDE_PLUGIN_ROOT\}/(.+)" ([\w-]+)', c).groups()
    assert (raiz / caminho).is_file() and (raiz / caminho).with_name(nome).is_file(), c
PY
check "plugin: sem versao fixa, cada commit novo chega em quem instalou" python3 - "$REPO_ROOT" <<'PY'
import json, pathlib, sys
pasta = pathlib.Path(sys.argv[1]) / '.claude-plugin'
le = lambda n: json.loads((pasta / n).read_text(encoding='utf-8'))
assert 'version' not in le('plugin.json')
assert all('version' not in p for p in le('marketplace.json')['plugins'])
PY
check "hooks com fim de linha de Linux em qualquer sistema" test -z "$(git -C "$REPO_ROOT" check-attr eol -- agent-hooks/run-hook.cmd agent-hooks/session-start agent-hooks/session-end hooks/pre-commit hooks/pre-push | grep -v ': lf$')"

echo
echo "==== test-hooks.sh ===="
echo "passed: $PASS"
echo "failed: $FAIL"
exit "$((FAIL > 0))"
