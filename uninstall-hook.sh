#!/usr/bin/env bash
# uninstall-hook.sh - Remove o hook SessionEnd instalado por install-hook.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETTINGS="${HOME}/.claude/settings.json"
. "${REPO_ROOT}/lib-paths.sh"

if ! tem_hook_envio; then
    echo "Nada a remover (hook de envio nao instalado)."
    exit 0
fi

BACKUP="${SETTINGS}.bak-$(date +%Y%m%d-%H%M%S)"
cp -f "$SETTINGS" "$BACKUP"
echo "Backup em: $BACKUP"

grava_hook_envio ""
echo "Hook removido."
