#!/usr/bin/env bash
# setup.sh - Instala o capybara nesta maquina depois do clone (Linux/Mac/Git Bash).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-paths.sh
. "${REPO_ROOT}/lib-paths.sh"

ABS_PATH="$REPO_ROOT"
echo "Repo detectado: $ABS_PATH"
ENCODED="$(encode_name "$ABS_PATH")"
echo "Pasta codificada do Claude: $ENCODED"

# sources.json default
SRC_CFG="${REPO_ROOT}/sources.json"
if [[ ! -f "$SRC_CFG" ]]; then
    DEFAULT_ROOT="$(dirname "$ABS_PATH")"
    cat > "$SRC_CFG" <<EOF
{
  "scan_roots": ["${DEFAULT_ROOT}"],
  "extra_projects": {}
}
EOF
    echo "Criado sources.json com scan_root default: $DEFAULT_ROOT"
fi

GUARDA="${HOME}/.claude/capybara-antes/$(date +%Y%m%d-%H%M%S)"
GUARDADOS=0

restaura_arquivo() {
    local src="$1" dst="$2" nome="$3"
    if [[ -e "$dst" ]]; then
        cmp -s "$src" "$dst" && return 0
        mkdir -p "$(dirname "$GUARDA/$nome")"
        cp -f "$dst" "$GUARDA/$nome"
        GUARDADOS=$((GUARDADOS + 1))
    else
        mkdir -p "$(dirname "$dst")"
    fi
    cp -f "$src" "$dst"
}

restaura_pasta() {
    local src="${1%/}" dst="$2" nome="$3" f
    while IFS= read -r -d '' f; do
        restaura_arquivo "$f" "$dst/${f#"$src"/}" "$nome/${f#"$src"/}"
    done < <(find "$src" -type f -print0)
}

restaurar_memorias() {
    local mem_repo
    mem_repo="$(get_memory_repo "$REPO_ROOT")"
    CLAUDE_HOME="${HOME}/.claude"
    TARGET_MEMORY="${CLAUDE_HOME}/projects/${ENCODED}/memory"
    if [[ ! -d "$TARGET_MEMORY" ]]; then
        mkdir -p "$TARGET_MEMORY"
        echo "Criado: $TARGET_MEMORY"
    else
        echo "Ja existia: $TARGET_MEMORY"
    fi

    COPIED=0
    SKIPPED=0
    CONSOLIDADA="$(padrao_consolidada "${mem_repo}/backups/projects")" || CONSOLIDADA='^$'
    for proj_dir in "${mem_repo}/backups/projects/"*/; do
        proj="$(basename "$proj_dir")"
        mem_dir="${proj_dir}memory"
        if [[ -d "$mem_dir" ]]; then
            for f in "$mem_dir"/*.md; do
                [[ -e "$f" ]] || continue
                fname="$(basename "$f")"
                [[ "$fname" == "MEMORY.md" || "$fname" =~ $CONSOLIDADA ]] && continue
                cp -f "$f" "${TARGET_MEMORY}/${proj}__${fname}"
                COPIED=$((COPIED + 1))
            done
        else
            SKIPPED=$((SKIPPED + 1))
        fi
    done
    echo "Copiados $COPIED arquivos de memoria ($SKIPPED projetos sem memoria)"

    for f in "$TARGET_MEMORY"/*__*__*.md; do
        [[ -e "$f" ]] || continue
        resto="${f##*/}"
        dono=""
        voltas=0
        while [[ "$resto" =~ $CONSOLIDADA ]]; do
            dono="${BASH_REMATCH[1]}"
            resto="${resto:${#BASH_REMATCH[0]}}"
            voltas=$((voltas + 1))
        done
        if [[ "$voltas" -gt 1 && -f "${mem_repo}/backups/projects/${dono}/memory/${resto}" ]]; then rm -f "$f"; fi
    done

    MEMORY_MD="${TARGET_MEMORY}/MEMORY.md"
    INDEX_TMP="$(mktemp)"

    # Indexar: file|proj|short|type|description
    for f in "$TARGET_MEMORY"/*__*.md; do
        [[ -e "$f" ]] || continue
        fname="$(basename "$f")"
        proj="${fname%%__*}"
        short="${fname#*__}"
        type_val="$(read_frontmatter_field "$f" 'type' 2>/dev/null || echo "")"
        desc="$(read_frontmatter_field "$f" 'description' 2>/dev/null || echo "")"
        printf '%s\t%s\t%s\t%s\t%s\n' "$fname" "$proj" "$short" "$type_val" "$desc" >> "$INDEX_TMP"
    done

    {
        echo "# Memoria consolidada - espelho do capybara-memory"
        echo
        echo "Auto-gerada por \`setup.sh\` em $(date +'%Y-%m-%d %H:%M'). Cada arquivo tem prefixo \`<projeto>__\` pra evitar colisao."
        echo
        echo "**Overview completo dos projetos:** ler \`CLAUDE.md\` na raiz do capybara-memory."
        echo
        echo "## Indice por tipo"
        echo
        for t in user feedback project reference; do
            count=$(awk -F'\t' -v t="$t" '$4==t' "$INDEX_TMP" | wc -l)
            [[ "$count" -eq 0 ]] && continue
            echo "### $t ($count)"
            awk -F'\t' -v t="$t" '$4==t' "$INDEX_TMP" | sort -t$'\t' -k2,2 -k3,3 | while IFS=$'\t' read -r fname proj short type_val desc; do
                if [[ -n "$desc" ]]; then
                    echo "- **[$proj]** [$short]($fname) - $desc"
                else
                    echo "- **[$proj]** [$short]($fname)"
                fi
            done
            echo
        done
        untyped=$(awk -F'\t' '$4==""' "$INDEX_TMP" | wc -l)
        if [[ "$untyped" -gt 0 ]]; then
            echo "### (sem type) ($untyped)"
            awk -F'\t' '$4==""' "$INDEX_TMP" | sort -t$'\t' -k2,2 -k3,3 | while IFS=$'\t' read -r fname proj short type_val desc; do
                if [[ -n "$desc" ]]; then
                    echo "- **[$proj]** [$short]($fname) - $desc"
                else
                    echo "- **[$proj]** [$short]($fname)"
                fi
            done
            echo
        fi

        echo "## Indice por projeto"
        echo
        cut -f2 "$INDEX_TMP" | sort -u | while read -r proj; do
            count=$(awk -F'\t' -v p="$proj" '$2==p' "$INDEX_TMP" | wc -l)
            echo "### $proj ($count)"
            awk -F'\t' -v p="$proj" '$2==p' "$INDEX_TMP" | sort -t$'\t' -k3,3 | while IFS=$'\t' read -r fname proj_v short type_val desc; do
                tlabel=""
                [[ -n "$type_val" ]] && tlabel=" \`[$type_val]\`"
                if [[ -n "$desc" ]]; then
                    echo "- [$short]($fname)$tlabel - $desc"
                else
                    echo "- [$short]($fname)$tlabel"
                fi
            done
            echo
        done
    } > "$MEMORY_MD"

    rm -f "$INDEX_TMP"

    echo
    echo "Restaurando globais ~/.claude/{skills,agents,commands,CLAUDE.md}..."
    GLOBAL_BK="${mem_repo}/backups/global"
    for sub in skills agents commands; do
        src="${GLOBAL_BK}/${sub}"
        dst="${CLAUDE_HOME}/${sub}"
        if [[ -d "$src" ]]; then
            n="$(find "$src" -type f 2>/dev/null | wc -l)"
            if [[ "$n" -gt 0 ]]; then
                restaura_pasta "$src" "$dst" "$sub"
                echo "  Restaurado: ~/.claude/${sub} (${n} arquivos)"
            fi
        fi
    done
    if [[ -f "${GLOBAL_BK}/CLAUDE.md" ]]; then
        restaura_arquivo "${GLOBAL_BK}/CLAUDE.md" "${CLAUDE_HOME}/CLAUDE.md" CLAUDE.md
        echo "  Restaurado: ~/.claude/CLAUDE.md"
    fi

    echo
    echo "Restaurando memoria e skills/agents/commands per-projeto..."
    mapfile -t SCAN_ROOTS < <(read_scan_roots "$REPO_ROOT")
    restored=0
    for bp in "${mem_repo}/backups/projects/"*/; do
        proj="$(basename "$bp")"
        target="$(find_projeto_local "$proj" "${bp%/}" "${SCAN_ROOTS[@]}")" || continue

        live="${CLAUDE_HOME}/projects/$(encode_name "$target")/memory"
        n=0
        while IFS= read -r -d '' f; do
            [[ -e "${live}/${f##*/}" ]] && continue
            mkdir -p "$live"
            cp "$f" "${live}/${f##*/}"
            n=$((n + 1))
        done < <(find "${bp%/}/memory" -maxdepth 1 -type f -print0 2>/dev/null)
        if [[ "$n" -gt 0 ]]; then
            echo "  Restaurado: ${live#"$HOME"/} (${n} arquivos)"
            restored=$((restored + 1))
        fi

        for sub in skills agents commands; do
            src_sub="${bp%/}/${sub}"
            [[ -d "$src_sub" ]] || continue
            n="$(find "$src_sub" -type f 2>/dev/null | wc -l)"
            [[ "$n" -gt 0 ]] || continue
            restaura_pasta "$src_sub" "${target}/.claude/${sub}" "projetos/${proj}/${sub}"
            echo "  Restaurado: ${proj}/.claude/${sub} (${n} arquivos)"
            restored=$((restored + 1))
        done
    done
    [[ "$restored" -eq 0 ]] && echo "  (nada per-projeto pra restaurar)"
    if [[ "$GUARDADOS" -gt 0 ]]; then
        echo
        echo "${GUARDADOS} arquivo(s) deste PC eram diferentes do backup. A versao daqui ficou em ${GUARDA}"
    fi
    echo
    echo "MEMORY.md em: $MEMORY_MD"
}

if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    echo "Memorias: nada restaurado (${BLOQUEIO})"
else
    restaurar_memorias
fi

echo
echo "Instalando skills Capybara globais..."
if [[ -f "${REPO_ROOT}/skills.sh" ]]; then
    if command -v pwsh >/dev/null 2>&1 || command -v powershell.exe >/dev/null 2>&1; then
        bash "${REPO_ROOT}/skills.sh" install || echo "  AVISO: skills.sh install falhou"
    else
        echo "  PowerShell nao encontrado; rode skills.cmd install no Windows ou instale pwsh."
    fi
else
    echo "  skills.sh nao encontrado; pulando"
fi

echo
echo "Ativando pre-commit hook..."
if [[ -d "${REPO_ROOT}/hooks" && -e "${REPO_ROOT}/.git" ]]; then
    (cd "$REPO_ROOT" && git config core.hooksPath "hooks") && \
        echo "  git config core.hooksPath = hooks"
fi

echo
echo "OK!"
if [[ -n "$BLOQUEIO" ]]; then
    echo
    echo "Se quiser as memorias neste PC tambem: bash memoria.sh ligar"
fi
