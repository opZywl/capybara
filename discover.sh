#!/usr/bin/env bash
# discover.sh - Descobre TODOS os projetos do PC (bash version)
# Modos: default | --deep | --ultra-deep

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

DEEP=0
ULTRA=0
for arg in "$@"; do
    case "$arg" in
        --deep) DEEP=1 ;;
        --ultra-deep) DEEP=1; ULTRA=1 ;;
        --help|-h) echo "Uso: bash discover.sh [--deep|--ultra-deep]"; exit 0 ;;
    esac
done

CLAUDE_PROJECTS="${HOME}/.claude/projects"
BP_ROOT="$(get_memory_repo "$REPO_ROOT")/backups/projects"
SELF_NAME="$(basename "$REPO_ROOT")"

echo
echo "==== capybara discover ===="
mapfile -t SCAN_ROOTS < <(read_scan_roots "$REPO_ROOT")
echo "Scan roots: $(IFS='; '; echo "${SCAN_ROOTS[*]}")"
[[ "$DEEP" == "1" ]] && echo "(deep scan ativo)"
echo

declare -A STATUS PROJ_MEM PROJ_SRC
shopt -s nullglob
for ed in "$CLAUDE_PROJECTS"/{[A-Za-z]-,}-*/; do
    encoded="$(basename "$ed")"
    info="$(get_project_name "$encoded" "$REPO_ROOT" "${SCAN_ROOTS[@]}")"
    proj_name="${info%%|*}"
    src_path="${info#*|}"
    [[ "$proj_name" == "$SELF_NAME" ]] && continue

    mem_dir="${ed}memory"
    mem_count=0
    if [[ -d "$mem_dir" ]]; then
        mem_count="$(find "$mem_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)"
    fi

    backup_dir="${BP_ROOT}/${proj_name}/memory"
    has_backup=0
    [[ -d "$backup_dir" ]] && has_backup=1

    if [[ "$mem_count" -eq 0 ]]; then
        STATUS["$proj_name"]="[--]"
    elif [[ -z "$src_path" ]]; then
        STATUS["$proj_name"]="[NS]"
    elif [[ "$has_backup" == "1" ]]; then
        STATUS["$proj_name"]="[BK]"
    else
        STATUS["$proj_name"]="[LM]"
    fi
    PROJ_MEM["$proj_name"]="$mem_count"
    PROJ_SRC["$proj_name"]="${src_path:-(nao resolvido)}"
done
shopt -u nullglob

# Filesystem scan
declare -A FS_PROJECTS
SCAN_TARGETS=()
for r in "${SCAN_ROOTS[@]}"; do
    [[ -d "$r" ]] && SCAN_TARGETS+=("$r")
done
if [[ "$DEEP" == "1" ]]; then
    for d in "/c/Users/${USER:-$LOGNAME}/Documents" "/c/dev" "/d" "/e"; do
        [[ -d "$d" ]] && SCAN_TARGETS+=("$d")
    done
fi
MAX_DEPTH=4
[[ "$ULTRA" == "1" ]] && MAX_DEPTH=999

echo "Escaneando ${#SCAN_TARGETS[@]} path(s)..."
for target in "${SCAN_TARGETS[@]}"; do
    while IFS= read -r dir; do
        [[ -z "$dir" ]] && continue
        name="$(basename "$dir")"
        [[ "$name" == "$SELF_NAME" ]] && continue
        if [[ -z "${FS_PROJECTS[$name]:-}" ]]; then
            FS_PROJECTS["$name"]="$dir"
        fi
    done < <(find_project_dirs "$target" "$MAX_DEPTH")
done

# Merge
for fs_name in "${!FS_PROJECTS[@]}"; do
    if [[ -z "${STATUS[$fs_name]:-}" ]]; then
        STATUS["$fs_name"]="[NM]"
        PROJ_MEM["$fs_name"]="0"
        PROJ_SRC["$fs_name"]="${FS_PROJECTS[$fs_name]}"
    elif [[ "${PROJ_SRC[$fs_name]}" == "(nao resolvido)" ]]; then
        PROJ_SRC["$fs_name"]="${FS_PROJECTS[$fs_name]}"
        if [[ "${STATUS[$fs_name]}" == "[NS]" && "${PROJ_MEM[$fs_name]}" -gt 0 ]]; then
            backup_dir="${BP_ROOT}/${fs_name}/memory"
            if [[ -d "$backup_dir" ]]; then
                STATUS["$fs_name"]="[BK]"
            else
                STATUS["$fs_name"]="[LM]"
            fi
        fi
    fi
done

declare -A TOTALS
TOTALS["BK"]=0; TOTALS["LM"]=0; TOTALS["NS"]=0; TOTALS["NM"]=0; TOTALS["--"]=0

echo
printf "%-4s %-32s %4s %s\n" "Cat" "Projeto" "Mem" "Source"
printf '%.0s-' {1..100}; echo

for name in $(echo "${!STATUS[@]}" | tr ' ' '\n' | sort); do
    st="${STATUS[$name]}"
    short="${st//[\[\]]/}"
    TOTALS["$short"]=$((${TOTALS["$short"]} + 1))
    printf "%-4s %-32s %4s %s\n" "$st" "$name" "${PROJ_MEM[$name]}" "${PROJ_SRC[$name]}"
done

echo
total=${#STATUS[@]}
echo "Total: $total projeto(s)"
echo "  [BK] Backed up:                     ${TOTALS[BK]}"
echo "  [LM] Local memory, drift no backup:  ${TOTALS[LM]}"
echo "  [NS] Memory mas source no resolvido: ${TOTALS[NS]}"
echo "  [NM] Sem memoria ainda (candidato):  ${TOTALS[NM]}"
echo "  [--] Sem memoria (vazio):            ${TOTALS[--]}"

if [[ "${TOTALS[NS]}" -gt 0 ]]; then
    echo
    echo "DICA: projetos [NS] - rode 'add-project.cmd <path>' pra resolver source."
fi
if [[ "${TOTALS[LM]}" -gt 0 ]]; then
    echo
    echo "DICA: projetos [LM] - rode 'sync.cmd' pra subir memoria local."
fi
echo
