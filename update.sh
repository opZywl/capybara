#!/usr/bin/env bash
# update.sh - Self-update: pull + setup + sync + status (bash version)
# Flags: --force-clean, --no-setup

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

FORCE_CLEAN=0
NO_SETUP=0
for arg in "$@"; do
    case "$arg" in
        --force-clean) FORCE_CLEAN=1 ;;
        --no-setup) NO_SETUP=1 ;;
    esac
done

. "${REPO_ROOT}/lib-paths.sh"
cd "$REPO_ROOT"

echo "=== 1/5 verificando working tree ==="
dirty="$(git status --porcelain 2>/dev/null)"
if [[ -n "$dirty" && "$FORCE_CLEAN" == "0" ]]; then
    echo "Working tree dirty:"
    echo "$dirty" | head -10 | sed 's/^/  /'
    echo
    echo "Commit ou stash antes, ou use --force-clean (perde mudancas)."
    exit 1
fi
if [[ -n "$dirty" && "$FORCE_CLEAN" == "1" ]]; then
    echo "AVISO: descartando mudancas nao commitadas (--force-clean)"
    git reset --hard HEAD >/dev/null 2>&1
    git clean -fd >/dev/null 2>&1
fi
echo "OK"
echo

echo "=== 2/5 git pull --rebase ==="
if ! git pull --rebase origin main 2>&1; then
    echo "Pull falhou. Resolva manualmente e re-rode."
    exit 1
fi
if ! memoria_bloqueio "$REPO_ROOT" >/dev/null; then
    MEM_REPO="$(get_memory_repo "$REPO_ROOT")"
    if ! git -C "$MEM_REPO" pull --rebase --autostash origin main 2>&1 || [[ -n "$(git -C "$MEM_REPO" ls-files --unmerged)" ]]; then
        git -C "$MEM_REPO" rebase --abort >/dev/null 2>&1
        echo "Nao deu pra juntar as memorias com o GitHub direto. O sync resolve antes do setup:"
        if ! bash "${REPO_ROOT}/sync.sh"; then
            echo "O sync tambem falhou. Parei antes do setup, pra nao restaurar memoria pela metade."
            exit 1
        fi
    fi
fi
echo

if [[ "$NO_SETUP" == "0" ]]; then
    echo "=== 3/5 setup ==="
    bash "${REPO_ROOT}/setup.sh"
    echo
else
    echo "=== 3/5 setup (pulado) ==="
    echo
fi

echo "=== 4/5 sync ==="
bash "${REPO_ROOT}/sync.sh"
echo

echo "=== 5/5 status ==="
bash "${REPO_ROOT}/status.sh"

echo
echo "Update completo."
