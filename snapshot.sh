#!/usr/bin/env bash
# snapshot.sh - Cria tag snapshot-YYYY-WW (ISO week) no capybara-memory + push.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORCE=0
for arg in "$@"; do [[ "$arg" == "--force" ]] && FORCE=1; done

YEAR="$(date +%G)"
WEEK="$(date +%V)"
TAG_NAME="snapshot-${YEAR}-W${WEEK}"

. "${REPO_ROOT}/lib-paths.sh"
if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    echo "Snapshot nao criado: ${BLOQUEIO}"
    memoria_desligada "$REPO_ROOT" && exit 0
    exit 1
fi
cd "$(get_memory_repo "$REPO_ROOT")"

if git rev-parse "$TAG_NAME" >/dev/null 2>&1; then
    if [[ "$FORCE" == "0" ]]; then
        echo "Tag '$TAG_NAME' ja existe. Use --force pra recriar."
        exit 0
    fi
    echo "Removendo tag existente '$TAG_NAME'..."
    git tag -d "$TAG_NAME" >/dev/null 2>&1
    git push origin ":refs/tags/${TAG_NAME}" >/dev/null 2>&1 || true
fi

echo "Criando tag '$TAG_NAME'..."
if ! git tag -a "$TAG_NAME" -m "Snapshot semanal $YEAR semana $WEEK"; then
    echo "Falha ao criar tag."
    exit 1
fi

echo "Push da tag..."
if ! git push origin "$TAG_NAME"; then
    echo "Push falhou (tag local mantida)."
    exit 1
fi
echo
echo "OK - snapshot $TAG_NAME criado e pushed."
