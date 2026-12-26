#!/usr/bin/env bash
# search-memory.sh - Busca full-text nas memorias (versao bash)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

CASE_SENSITIVE=0
USE_BACKUP=0
USE_REGEX=0
TERM=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --case|-CaseSensitive) CASE_SENSITIVE=1; shift ;;
        --backup) USE_BACKUP=1; shift ;;
        --regex) USE_REGEX=1; shift ;;
        --help|-h) TERM="__help__"; shift ;;
        *) TERM="$1"; shift ;;
    esac
done

if [[ -z "$TERM" || "$TERM" == "__help__" ]]; then
    echo "Uso:"
    echo "  bash search-memory.sh \"<termo>\"          busca case-insensitive no source"
    echo "  bash search-memory.sh --case \"<termo>\"   case-sensitive"
    echo "  bash search-memory.sh --backup \"<termo>\" busca no capybara-memory"
    echo "  bash search-memory.sh --regex \"<padrao>\" interpreta como regex"
    exit 1
fi

if [[ "$USE_BACKUP" == "1" ]]; then
    SEARCH_ROOT="$(backup_projects "$REPO_ROOT")"
    SOURCE_LABEL="capybara-memory/backups/"
else
    SEARCH_ROOT="${HOME}/.claude/projects"
    SOURCE_LABEL="~/.claude/projects/"
fi

if [[ ! -d "$SEARCH_ROOT" ]]; then
    echo "Diretorio nao existe: $SEARCH_ROOT"
    exit 1
fi

echo "Buscando \"$TERM\" em $SOURCE_LABEL"
echo "======================================================================"
echo

GREP_FLAGS="-n"
if [[ "$CASE_SENSITIVE" == "0" ]]; then GREP_FLAGS="${GREP_FLAGS}i"; fi
if [[ "$USE_REGEX" == "0" ]]; then GREP_FLAGS="${GREP_FLAGS}F"; fi

TOTAL=0
declare -A BY_PROJECT
while IFS= read -r -d '' f; do
    [[ "$f" == *"/memory/"* ]] || continue
    matches="$(grep $GREP_FLAGS -- "$TERM" "$f" 2>/dev/null || true)"
    [[ -z "$matches" ]] && continue
    rel="${f#$SEARCH_ROOT/}"
    proj="${rel%%/*}"
    memfile="$(basename "$f")"
    while IFS= read -r line; do
        BY_PROJECT["$proj"]+="$memfile|$line"$'\n'
        TOTAL=$((TOTAL + 1))
    done <<< "$matches"
done < <(find "$SEARCH_ROOT" -name '*.md' -type f -print0 2>/dev/null)

if [[ "$TOTAL" -eq 0 ]]; then
    echo "Nenhuma ocorrencia encontrada."
    exit 0
fi

[[ "$USE_BACKUP" == "1" ]] || carrega_indice "$REPO_ROOT"
for proj in "${!BY_PROJECT[@]}"; do
    count=$(echo -n "${BY_PROJECT["$proj"]}" | grep -c '^' || true)
    PROJ_NOME="$proj"
    [[ "$USE_BACKUP" == "1" ]] || acha_projeto "$proj"
    echo "## $PROJ_NOME ($count ocorrencia(s))"
    last_file=""
    while IFS='|' read -r memfile line; do
        [[ -z "$memfile" ]] && continue
        if [[ "$memfile" != "$last_file" ]]; then
            echo "  $memfile:"
            last_file="$memfile"
        fi
        echo "    $line"
    done <<< "${BY_PROJECT["$proj"]}"
    echo
done

echo "Total: $TOTAL ocorrencia(s)."
