#!/usr/bin/env bash
# health.sh - Relatorio de saude do backup de memorias (bash version)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

DAYS=90
while [[ $# -gt 0 ]]; do
    case "$1" in
        --days) DAYS="$2"; shift 2 ;;
        *) shift ;;
    esac
done

BP_ROOT="$(backup_projects "$REPO_ROOT")"
CUTOFF=$(( $(date +%s) - DAYS*86400 ))

OLD=()
NO_FM=()
NO_DESC=()
INVALID_TYPE=()
NO_SRC=()
declare -A DUP_NAMES

for p in "$BP_ROOT"/*/; do
    proj="$(basename "$p")"
    mem_dir="${p}memory"
    [[ -d "$mem_dir" ]] || continue
    [[ -f "${p}SOURCE.txt" ]] || NO_SRC+=("$proj")

    for f in "$mem_dir"/*.md; do
        [[ -f "$f" ]] || continue
        name="$(basename "$f")"
        [[ "$name" == "MEMORY.md" ]] && continue
        key="${proj}/${name}"

        mtime="$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || echo 0)"
        if [[ "$mtime" -lt "$CUTOFF" ]]; then
            age_days=$(( ($(date +%s) - mtime) / 86400 ))
            OLD+=("${age_days}|${key}")
        fi

        first_line="$(head -1 "$f")"
        if [[ "$first_line" != "---" ]]; then
            NO_FM+=("$key")
        else
            desc="$(read_frontmatter_field "$f" 'description' 2>/dev/null || true)"
            [[ -z "$desc" ]] && NO_DESC+=("$key")
            type_val="$(read_frontmatter_field "$f" 'type' 2>/dev/null || true)"
            case "$type_val" in
                user|feedback|project|reference) ;;
                *) INVALID_TYPE+=("${key} (type=${type_val})") ;;
            esac
        fi

        DUP_NAMES["$name"]+="${proj} "
    done
done

echo "==== Memory health report ===="
echo "Cutoff: $DAYS dias"
echo

if [[ ${#OLD[@]} -gt 0 ]]; then
    echo "--- Memorias antigas (>$DAYS dias) ---"
    printf '%s\n' "${OLD[@]}" | sort -t'|' -k1 -n -r | while IFS='|' read -r days key; do
        printf "  %4dd  %s\n" "$days" "$key"
    done
    echo
fi

[[ ${#NO_FM[@]} -gt 0 ]] && { echo "--- Sem frontmatter YAML ---"; printf '  %s\n' "${NO_FM[@]}"; echo; }
[[ ${#NO_DESC[@]} -gt 0 ]] && { echo "--- Sem campo description: ---"; printf '  %s\n' "${NO_DESC[@]}"; echo; }
[[ ${#INVALID_TYPE[@]} -gt 0 ]] && { echo "--- type invalido ---"; printf '  %s\n' "${INVALID_TYPE[@]}"; echo; }

DUP_COUNT=0
for name in "${!DUP_NAMES[@]}"; do
    projs="${DUP_NAMES[$name]}"
    nprojs=$(echo "$projs" | wc -w)
    if [[ "$nprojs" -gt 1 ]]; then
        if [[ "$DUP_COUNT" -eq 0 ]]; then
            echo "--- Mesmo nome em mais de 1 projeto ---"
        fi
        echo "  $name"
        for pr in $projs; do echo "    - $pr"; done
        DUP_COUNT=$((DUP_COUNT + 1))
    fi
done
[[ "$DUP_COUNT" -gt 0 ]] && echo

[[ ${#NO_SRC[@]} -gt 0 ]] && { echo "--- Projetos sem SOURCE.txt ---"; printf '  %s (rode sync.sh pra gerar)\n' "${NO_SRC[@]}"; echo; }

TOTAL=$(( ${#OLD[@]} + ${#NO_FM[@]} + ${#NO_DESC[@]} + ${#INVALID_TYPE[@]} + ${#NO_SRC[@]} + DUP_COUNT ))
if [[ "$TOTAL" -eq 0 ]]; then
    echo "Saude OK - sem issues."
else
    echo "Total: $TOTAL item(s) com issues."
fi
