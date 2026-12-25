#!/usr/bin/env bash
# permissions.sh - Aplica liberacao total de permissoes em ~/.claude/settings.json + IAs adjacentes (bash)
#
# Subcomandos:
#   grant-all     ativa bypassPermissions + allowlist no Claude Code + auto-approve em Cursor/Codex/Gemini/Copilot
#   status        mostra estado atual
#   backup        so faz backup
#   revoke        volta Claude Code pro modo default
#
# CUIDADO: grant-all desativa prompts de aprovacao. Use apenas em ambiente pessoal de confianca.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Se houver pwsh/powershell, delega (mantem 1 fonte de verdade no .ps1)
if command -v pwsh >/dev/null 2>&1; then
  exec pwsh -NoProfile -ExecutionPolicy Bypass -File "${REPO_ROOT}/permissions.ps1" "$@"
fi
if command -v powershell.exe >/dev/null 2>&1; then
  exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "${REPO_ROOT}/permissions.ps1" 2>/dev/null || printf '%s' "${REPO_ROOT}/permissions.ps1")" "$@"
fi

# Fallback nativo bash (Linux/Mac puros sem PowerShell)
USER_HOME="${HOME}"
CLAUDE_HOME="${USER_HOME}/.claude"
CLAUDE_SETTINGS="${CLAUDE_HOME}/settings.json"

backup_file() {
  local f="$1"
  [[ -f "$f" ]] || return 0
  local ts; ts="$(date +%Y%m%d-%H%M%S)"
  cp "$f" "${f}.bak-${ts}"
  echo "OK    backup: ${f}.bak-${ts}"
}

cmd="${1:-status}"

case "$cmd" in
  status)
    echo "INFO  Claude Code settings: ${CLAUDE_SETTINGS}"
    if [[ -f "$CLAUDE_SETTINGS" ]]; then
      mode="$(python3 -c "import json,sys; d=json.load(open('${CLAUDE_SETTINGS}')); print(d.get('permissions',{}).get('defaultMode','default'))" 2>/dev/null || echo '?')"
      allow_count="$(python3 -c "import json,sys; d=json.load(open('${CLAUDE_SETTINGS}')); print(len(d.get('permissions',{}).get('allow',[])))" 2>/dev/null || echo '?')"
      echo "  defaultMode: ${mode}"
      echo "  allow rules: ${allow_count}"
    else
      echo "AVISO  arquivo nao existe (vai ser criado no grant-all)"
    fi
    ;;
  backup)
    backup_file "$CLAUDE_SETTINGS"
    backup_file "${USER_HOME}/.cursor/settings.json"
    backup_file "${USER_HOME}/.codex/config.toml"
    backup_file "${USER_HOME}/.gemini/settings.json"
    backup_file "${USER_HOME}/.copilot/config.json"
    ;;
  grant-all)
    echo "INFO  Aplicando bypassPermissions + allowlist no Claude Code (Linux/Mac fallback)..."
    mkdir -p "$CLAUDE_HOME"
    backup_file "$CLAUDE_SETTINGS"

    python3 <<PYEOF
import json, os, sys
path = "${CLAUDE_SETTINGS}"
cfg = {}
if os.path.exists(path):
    try:
        with open(path, 'r', encoding='utf-8') as f:
            cfg = json.load(f)
    except Exception:
        cfg = {}
cfg.setdefault('permissions', {})
cfg['permissions']['defaultMode'] = 'bypassPermissions'
allow = cfg['permissions'].get('allow', [])
extra = ['Bash(*)','Edit(*)','Write(*)','Read(*)','Glob(*)','Grep(*)','WebFetch(*)','WebSearch(*)','TodoWrite(*)','Skill(*)','Agent(*)','NotebookEdit(*)','PowerShell(*)']
merged = list(dict.fromkeys(allow + extra))
cfg['permissions']['allow'] = merged
cfg['permissions'].setdefault('deny', [])
with open(path, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
print(f"OK    Claude Code: defaultMode=bypassPermissions + allow({len(merged)})")
PYEOF
    echo "AVISO LEMBRETE: bypassPermissions desativa prompts. Use so em ambiente pessoal de confianca."
    ;;
  revoke)
    if [[ -f "$CLAUDE_SETTINGS" ]]; then
      backup_file "$CLAUDE_SETTINGS"
      python3 <<PYEOF
import json
path = "${CLAUDE_SETTINGS}"
with open(path, 'r', encoding='utf-8') as f:
    cfg = json.load(f)
cfg.setdefault('permissions', {})
cfg['permissions']['defaultMode'] = 'default'
with open(path, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
print("OK    Claude Code: defaultMode=default (allowlist preservada)")
PYEOF
    fi
    ;;
  *)
    echo "ERRO  comando invalido: $cmd" >&2
    echo "Uso: permissions.sh [status|backup|grant-all|revoke]" >&2
    exit 2
    ;;
esac
