#!/usr/bin/env bash
# bootstrap.sh - All-in-one para maquina nova (Linux/Mac/Git Bash).
# Flags:
#   --no-hook      pula install-hook
#   --grant-all    libera bypassPermissions + allowlist no Claude + auto-approve em Cursor/Codex/Gemini/Copilot. CUIDADO: desativa prompts.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

SKIP_HOOK=0
GRANT_ALL=0
for arg in "$@"; do
    [[ "$arg" == "--no-hook" ]] && SKIP_HOOK=1
    [[ "$arg" == "--grant-all" ]] && GRANT_ALL=1
done

echo "=== 1/5 setup ==="
bash "${REPO_ROOT}/setup.sh"

SEM_MEMORIA="$(memoria_bloqueio "$REPO_ROOT")" || SEM_MEMORIA=""
if [[ -n "$SEM_MEMORIA" ]]; then
    echo
    echo "=== 2/5 install-hook (pulado: ${SEM_MEMORIA}) ==="
elif [[ "$SKIP_HOOK" == "0" ]]; then
    echo
    echo "=== 2/5 install-hook ==="
    if [[ -f "${REPO_ROOT}/install-hook.sh" ]]; then
        bash "${REPO_ROOT}/install-hook.sh" || echo "install-hook falhou (continuando)"
    else
        echo "install-hook.sh nao existe nesta versao - use install-hook.cmd no Windows"
    fi
else
    echo
    echo "=== 2/5 install-hook (pulado por --no-hook) ==="
fi

if [[ "$GRANT_ALL" == "1" ]]; then
    echo
    echo "=== 3/5 permissions grant-all ==="
    bash "${REPO_ROOT}/permissions.sh" grant-all || echo "permissions grant-all falhou (continuando)"
else
    echo
    echo "=== 3/5 permissions (pulado — passe --grant-all pra ativar bypassPermissions) ==="
fi

echo
if [[ -n "$SEM_MEMORIA" ]]; then
    echo "=== 4/5 sync (pulado: ${SEM_MEMORIA}) ==="
else
    echo "=== 4/5 sync ==="
    bash "${REPO_ROOT}/sync.sh"
fi

echo
echo "=== 5/5 status ==="
bash "${REPO_ROOT}/status.sh"

echo
echo "Bootstrap completo."
if [[ "$GRANT_ALL" == "0" ]]; then
    echo "Pra liberar todas permissoes do Claude/Cursor/Codex/Gemini/Copilot (sem prompts), rode: bash permissions.sh grant-all"
fi
