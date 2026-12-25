#!/usr/bin/env bash
# status.sh - Dashboard simplificado do backup (versao bash)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"
MEM_REPO="$(get_memory_repo "$REPO_ROOT")"
CLAUDE_HOME="${HOME}/.claude"

echo "==== capybara backup status ===="
echo "Repo: $REPO_ROOT"
echo "Memorias: $MEM_REPO"
if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then echo "Envio: parado - ${BLOQUEIO}"; else echo "Envio: ligado"; fi
echo

cd "$REPO_ROOT"
echo "--- Git ---"
echo "  Branch: $(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
git status -sb 2>/dev/null | head -1 | sed 's/^/  Status: /'
last_sync="$(git -C "$MEM_REPO" log --pretty=format:'%h %ar  %s' --grep='^sync:' -1 2>/dev/null || true)"
echo "  Ultimo sync commit: ${last_sync:-(nenhum ainda)}"
dirty="$(git status --porcelain 2>/dev/null)"
if [[ -z "$dirty" ]]; then
    echo "  Working tree limpo."
else
    echo "  Dirty files:"
    echo "$dirty" | head -10 | sed 's/^/    /'
fi
echo

echo "--- Hook SessionEnd ---"
if tem_hook_envio; then
    echo "  Instalado."
else
    echo "  Nao instalado. Para ativar: bash memoria.sh ligar"
fi
echo

echo "--- Skills Capybara ---"
repo_skills="$(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' 2>/dev/null | wc -l | tr -d ' ')"
installed_skills="$(find "${CLAUDE_HOME}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' 2>/dev/null | wc -l | tr -d ' ')"
echo "  Ativas no repo: ${repo_skills}"
echo "  Instaladas em ~/.claude/skills: ${installed_skills}"
if [[ -f "${CLAUDE_HOME}/settings.json" ]] && grep -q "agent-hooks.*run-hook.cmd" "${CLAUDE_HOME}/settings.json" 2>/dev/null; then
    echo "  Hook SessionStart: instalado"
else
    echo "  Hook SessionStart: nao instalado. Para ativar: skills.cmd install"
fi
echo

echo "--- Ultimas 5 entradas do logs/sync.log ---"
if [[ -f "${REPO_ROOT}/logs/sync.log" ]]; then
    tail -5 "${REPO_ROOT}/logs/sync.log" | sed 's/^/  /'
else
    echo "  (nenhum log ainda)"
fi
echo
echo "Para diff detalhado per projeto, rode: status.cmd (Windows) - versao PowerShell tem visao completa."
