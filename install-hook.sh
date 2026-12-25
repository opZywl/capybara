#!/usr/bin/env bash
# install-hook.sh - Instala hook SessionEnd em ~/.claude/settings.json
# que dispara sync.sh em background quando Claude Code encerra sessao.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYNC_SH="${REPO_ROOT}/sync.sh"
SETTINGS="${HOME}/.claude/settings.json"

. "${REPO_ROOT}/lib-paths.sh"
if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    echo "Hook nao instalado: ${BLOQUEIO}"
    memoria_desligada "$REPO_ROOT" && exit 0
    exit 1
fi

if [[ ! -f "$SYNC_SH" ]]; then
    echo "ERRO: sync.sh nao encontrado em $REPO_ROOT"
    exit 1
fi

mkdir -p "$(dirname "$SETTINGS")"

if [[ -f "$SETTINGS" ]]; then
    BACKUP="${SETTINGS}.bak-$(date +%Y%m%d-%H%M%S)"
    cp -f "$SETTINGS" "$BACKUP"
    echo "Backup do settings.json em: $BACKUP"
else
    echo "{}" > "$SETTINGS"
fi

CMD_LINE="bash \"${SYNC_SH}\" --background"

grava_hook_envio "$CMD_LINE"

echo
echo "Hook SessionEnd instalado em $SETTINGS"
echo "Comando: $CMD_LINE"
echo
echo "Toda vez que voce fechar Claude Code, sync.sh roda em background."
echo "Pra remover: bash uninstall-hook.sh"
