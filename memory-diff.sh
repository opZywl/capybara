#!/usr/bin/env bash
# memory-diff.sh - Diff entre source e backup de uma memoria

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

if [[ $# -eq 0 || "${1:-}" == "--help" ]]; then
    echo "Uso:"
    echo "  bash memory-diff.sh <projeto> <memoria.md>"
    echo "  bash memory-diff.sh <projeto>              # lista memorias"
    exit 1
fi

PROJ="$1"
BP_ROOT="$(backup_projects "$REPO_ROOT")"
BP="${BP_ROOT}/${PROJ}"
if [[ ! -d "$BP" ]]; then
    echo "Projeto nao existe no backup: $PROJ"
    exit 1
fi

carrega_indice "$REPO_ROOT"
if ! acha_local "$PROJ"; then
    echo "Nao achei a pasta de $PROJ neste PC. Para indicar: bash add-project.sh <pasta> --nome $PROJ"
    exit 1
fi

ENC="$(encode_name "$LOCAL")"
SRC_MEM="${HOME}/.claude/projects/${ENC}/memory"

if [[ $# -eq 1 ]]; then
    echo "Memorias em backup ($BP/memory/):"
    [[ -d "${BP}/memory" ]] && ls -1 "${BP}/memory" 2>/dev/null | sed 's/^/  /'
    echo
    echo "Memorias em source ($SRC_MEM/):"
    [[ -d "$SRC_MEM" ]] && ls -1 "$SRC_MEM" 2>/dev/null | sed 's/^/  /'
    exit 0
fi

MEM="$2"
SRC_FILE="${SRC_MEM}/${MEM}"
DST_FILE="${BP}/memory/${MEM}"

if [[ ! -f "$SRC_FILE" && ! -f "$DST_FILE" ]]; then
    echo "Memoria '$MEM' nao existe em lugar nenhum."
    exit 1
fi
if [[ ! -f "$SRC_FILE" ]]; then
    echo "(source nao existe - so no backup)"
    cat "$DST_FILE"
    exit 0
fi
if [[ ! -f "$DST_FILE" ]]; then
    echo "(backup nao existe - so no source)"
    cat "$SRC_FILE"
    exit 0
fi

if cmp -s "$SRC_FILE" "$DST_FILE"; then
    echo "IDENTICOS"
    exit 0
fi

echo "Source: $SRC_FILE"
echo "Backup: $DST_FILE"
echo
diff -u "$DST_FILE" "$SRC_FILE" || true
