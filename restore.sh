#!/usr/bin/env bash
# restore.sh - Restaura memoria de 1 projeto ou todos
# Uso: bash restore.sh <nome> | --all | --list

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

BP_ROOT="$(backup_projects "$REPO_ROOT")"

if [[ $# -eq 0 || "${1:-}" == "--help" ]]; then
    echo "Uso:"
    echo "  bash restore.sh <nome>   restaura 1 projeto"
    echo "  bash restore.sh --all    restaura todos"
    echo "  bash restore.sh --list   lista disponiveis"
    exit 1
fi

if [[ "$1" == "--list" ]]; then
    for d in "$BP_ROOT"/*/; do
        name="$(basename "$d")"
        if [[ -d "${d}memory" ]] && [[ -n "$(find "${d}memory" -maxdepth 1 -type f 2>/dev/null | head -1)" ]]; then
            mark="memory"
        else
            mark="      "
        fi
        src="(sem SOURCE.txt)"
        if [[ -f "${d}SOURCE.txt" ]]; then
            src="$(tr -d '\r\n' < "${d}SOURCE.txt")"
        fi
        printf "%-30s %s  source: %s\n" "$name" "$mark" "$src"
    done
    exit 0
fi

if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    echo "[restore] ${BLOQUEIO}"
    exit 1
fi

carrega_indice "$REPO_ROOT"

restore_one() {
    local proj_name="$1"
    local bp="${BP_ROOT}/${proj_name}"
    if [[ ! -d "$bp" ]]; then
        echo "ERRO: projeto nao existe no backup: $proj_name"
        return 1
    fi

    local src_path
    if acha_local "$proj_name"; then
        src_path="$LOCAL"
    else
        src_path="${SCAN_ROOTS[0]}/${proj_name}"
        echo "AVISO: a pasta de $proj_name nao esta neste PC. A memoria vai valer quando o projeto estiver em $src_path"
        echo "       Vai ficar em outra pasta? Baixe o projeto, rode bash add-project.sh <pasta> --nome $proj_name e restaure de novo."
    fi

    local encoded
    encoded="$(encode_name "$src_path")"
    local dst_memory="${HOME}/.claude/projects/${encoded}/memory"
    echo "Restaurando $proj_name -> $dst_memory"
    mkdir -p "$dst_memory"

    if [[ -d "${bp}/memory" ]]; then
        count=0
        for f in "${bp}/memory"/*; do
            [[ -f "$f" ]] || continue
            cp -f "$f" "$dst_memory/$(basename "$f")"
            count=$((count + 1))
        done
        echo "  memory: $count arquivos"
    fi

    if [[ -d "$src_path" ]]; then
        for sub in skills agents commands; do
            src_sub="${bp}/${sub}"
            [[ -d "$src_sub" ]] || continue
            n="$(find "$src_sub" -type f 2>/dev/null | wc -l)"
            [[ "$n" -gt 0 ]] || continue
            dst_sub="${src_path}/.claude/${sub}"
            mkdir -p "$dst_sub"
            cp -rf "$src_sub"/* "$dst_sub"/
            echo "  .claude/$sub: $n arquivos"
        done
    fi
}

if [[ "$1" == "--all" ]]; then
    for d in "$BP_ROOT"/*/; do
        restore_one "$(basename "$d")"
    done
    echo
    echo "Restore --all completo."
else
    restore_one "$1"
    echo
    echo "Restore de '$1' completo."
fi
