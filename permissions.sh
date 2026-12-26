#!/usr/bin/env bash
# permissions.sh - Mostra ou muda o que o Claude Code pode fazer sem pedir aprovacao (bash)
#
# Subcomandos:
#   status      mostra o estado atual sem mudar nada
#   backup      so copia os arquivos de configuracao
#   grant-all   desliga os pedidos de aprovacao do Claude Code
#   revoke      volta o Claude Code para o modo que pede aprovacao
#
# CUIDADO: depois do grant-all o Claude Code roda comando e edita arquivo sem perguntar.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if command -v pwsh >/dev/null 2>&1; then
  exec pwsh -NoProfile -ExecutionPolicy Bypass -File "${REPO_ROOT}/permissions.ps1" "$@"
fi
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "${REPO_ROOT}/permissions.ps1")" "$@"
fi

CLAUDE_SETTINGS="${HOME}/.claude/settings.json"

backup_file() {
  local f="$1" copia
  [[ -f "$f" ]] || return 0
  copia="${f}.bak-$(date +%Y%m%d-%H%M%S)"
  cp "$f" "$copia"
  echo "OK    backup: ${copia}"
}

no_settings() {
  local py
  py="$(command -v python3 || command -v python || true)"
  [[ -n "$py" ]] || { echo "ERRO  Falta o Python 3 para ler o settings.json (python3 no PATH)." >&2; return 1; }
  "$py" - "$1" "$CLAUDE_SETTINGS" <<'PY'
import json, os, sys

acao, caminho = sys.argv[1:3]
cfg = {}
if os.path.exists(caminho):
    with open(caminho, encoding='utf-8-sig') as f:
        texto = f.read()
    if texto.strip():
        try:
            cfg = json.loads(texto)
        except ValueError:
            cfg = None
        if not isinstance(cfg, dict):
            sys.exit(f'ERRO  Nao consegui ler {caminho} (comentario, virgula sobrando ou arquivo cortado). Nada foi mudado.')

permissoes = cfg.get('permissions') or {}
if acao == 'status':
    print(f"  defaultMode: {permissoes.get('defaultMode', 'default (pede aprovacao)')}")
    print(f"  allow rules: {len(permissoes.get('allow') or [])}")
elif acao in ('grant-all', 'revoke'):
    tudo = ['Bash(*)', 'Edit(*)', 'Write(*)', 'Read(*)', 'Glob(*)', 'Grep(*)', 'WebFetch(*)', 'WebSearch(*)',
            'TodoWrite(*)', 'Skill(*)', 'Agent(*)', 'NotebookEdit(*)', 'PowerShell(*)']
    if acao == 'grant-all':
        permissoes['defaultMode'] = 'bypassPermissions'
        permissoes['allow'] = list(dict.fromkeys((permissoes.get('allow') or []) + tudo))
        permissoes.setdefault('deny', [])
    else:
        permissoes['defaultMode'] = 'default'
        permissoes['allow'] = [r for r in permissoes.get('allow') or [] if r not in tudo]
    cfg['permissions'] = permissoes
    os.makedirs(os.path.dirname(caminho), exist_ok=True)
    with open(caminho, 'w', encoding='utf-8') as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)
        f.write('\n')
    print(f"OK    Claude Code: defaultMode={permissoes['defaultMode']}")
PY
}

cmd="${1:-status}"

case "$cmd" in
  status)
    echo "INFO  Claude Code settings: ${CLAUDE_SETTINGS}"
    if [[ -f "$CLAUDE_SETTINGS" ]]; then no_settings status; else echo "  arquivo ainda nao existe"; fi
    ;;
  backup)
    backup_file "$CLAUDE_SETTINGS"
    backup_file "${HOME}/.cursor/settings.json"
    backup_file "${HOME}/.codex/config.toml"
    backup_file "${HOME}/.gemini/settings.json"
    backup_file "${HOME}/.copilot/config.json"
    ;;
  grant-all)
    no_settings confere
    backup_file "$CLAUDE_SETTINGS"
    no_settings grant-all
    echo "AVISO O Claude Code nao pede mais aprovacao. Para voltar: bash permissions.sh revoke"
    ;;
  revoke)
    if [[ -f "$CLAUDE_SETTINGS" ]]; then
      no_settings confere
      backup_file "$CLAUDE_SETTINGS"
      no_settings revoke
    fi
    ;;
  *)
    echo "ERRO  comando invalido: $cmd" >&2
    echo "Uso: permissions.sh [status|backup|grant-all|revoke]" >&2
    exit 2
    ;;
esac
