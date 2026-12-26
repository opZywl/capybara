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
    caminho_pra_guardar "$(dirname "$ABS_PATH")"
    DEFAULT_ROOT="${REPLY//\\//}"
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
SO_DAQUI=0
TRAZIDOS=0

guarda_antes() {
    mkdir -p "$(dirname "$GUARDA/$2")"
    cp -f "$1" "$GUARDA/$2"
    GUARDADOS=$((GUARDADOS + 1))
}

restaura_arquivo() {
    local src="$1" dst="$2" nome="$3" chave="$4" marca daqui
    marca="$(marca_de "$src")"
    if [[ -e "$dst" ]]; then
        daqui="$(marca_de "$dst")"
        if [[ "$daqui" == "$marca" ]]; then ENVIADO["$chave"]="$marca"; return 0; fi
        if [[ "${ENVIADO["$chave"]:-}" == "$marca" ]]; then SO_DAQUI=$((SO_DAQUI + 1)); return 0; fi
        if ! sem_mudanca_aqui "$mem_repo" "$chave" "$dst" "$daqui"; then
            [[ -n "$nome" ]] || return 0
            guarda_antes "$dst" "$nome"
        fi
    fi
    mkdir -p "$(dirname "$dst")"
    cp -f "$src" "$dst"
    ENVIADO["$chave"]="$marca"
    TRAZIDOS=$((TRAZIDOS + 1))
}

restaura_pasta() {
    local src="${1%/}" dst="$2" nome="$3" chave="$4" f
    while IFS= read -r -d '' f; do
        restaura_arquivo "$f" "$dst/${f#"$src"/}" "$nome/${f#"$src"/}" "$chave/${f#"$src"/}"
    done < <(find "$src" -type f -print0)
}

restaurar_memorias() {
    local mem_repo chave
    mem_repo="$(get_memory_repo "$REPO_ROOT")"
    le_enviados "$mem_repo"
    carrega_indice "$REPO_ROOT"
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
        [[ -d "$proj_dir" ]] || continue
        proj="${proj_dir%/}"
        proj="${proj##*/}"
        mem_dir="${proj_dir}memory"
        if [[ -d "$mem_dir" ]]; then
            for f in "$mem_dir"/*.md; do
                [[ -e "$f" ]] || continue
                fname="${f##*/}"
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
    if [[ -f "$MEMORY_MD" ]] && ! indice_gerado "$MEMORY_MD"; then guarda_antes "$MEMORY_MD" memoria-do-capybara/MEMORY.md; fi
    INDEX_TMP="$(mktemp)"

    # Indexar: file|proj|short|type|description
    for f in "$TARGET_MEMORY"/*__*.md; do
        [[ -e "$f" ]] || continue
        fname="${f##*/}"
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
            TRAZIDOS=0
            restaura_pasta "$src" "$dst" "$sub" "backups/global/$sub"
            if [[ "$TRAZIDOS" -gt 0 ]]; then echo "  Restaurado: ~/.claude/${sub} (${TRAZIDOS} arquivos)"; fi
        fi
    done
    if [[ -f "${GLOBAL_BK}/CLAUDE.md" ]]; then
        TRAZIDOS=0
        restaura_arquivo "${GLOBAL_BK}/CLAUDE.md" "${CLAUDE_HOME}/CLAUDE.md" CLAUDE.md backups/global/CLAUDE.md
        if [[ "$TRAZIDOS" -gt 0 ]]; then echo "  Restaurado: ~/.claude/CLAUDE.md"; fi
    fi

    echo
    echo "Restaurando memoria e skills/agents/commands per-projeto..."
    restored=0
    for bp in "${mem_repo}/backups/projects/"*/; do
        [[ -d "$bp" ]] || continue
        proj="${bp%/}"
        proj="${proj##*/}"
        acha_local "$proj" || continue
        target="$LOCAL"
        encoded="$(encode_name "$target")"
        acha_projeto "$encoded"
        [[ "${PROJ_NOME,,}" == "${proj,,}" ]] || continue
        codigo_comparavel "$encoded"
        da_copia="${REPLY}|backups/projects/${proj}"

        live="${CLAUDE_HOME}/projects/${encoded}/memory"
        gerado=0
        if indice_gerado "${live}/MEMORY.md"; then gerado=1; fi
        TRAZIDOS=0
        while IFS= read -r -d '' f; do
            fname="${f##*/}"
            if [[ "$gerado" == "1" && ( "$fname" == MEMORY.md || "$fname" =~ $CONSOLIDADA ) ]]; then continue; fi
            rel="${f#"${bp%/}/memory/"}"
            restaura_arquivo "$f" "${live}/${rel}" '' "${da_copia}/memory/${rel}"
        done < <(find "${bp%/}/memory" -type f -print0 2>/dev/null)
        if [[ "$TRAZIDOS" -gt 0 ]]; then
            echo "  Restaurado: ${live#"$HOME"/} (${TRAZIDOS} arquivos)"
            restored=$((restored + 1))
        fi

        for sub in skills agents commands; do
            src_sub="${bp%/}/${sub}"
            [[ -d "$src_sub" ]] || continue
            TRAZIDOS=0
            restaura_pasta "$src_sub" "${target}/.claude/${sub}" "projetos/${proj}/${sub}" "${da_copia}/${sub}"
            [[ "$TRAZIDOS" -gt 0 ]] || continue
            echo "  Restaurado: ${proj}/.claude/${sub} (${TRAZIDOS} arquivos)"
            restored=$((restored + 1))
        done
    done
    [[ "$restored" -eq 0 ]] && echo "  (nada per-projeto pra restaurar)"
    INDEX_TMP="$(mktemp)"
    for chave in "${!ENVIADO[@]}"; do printf '%s  %s\n' "${ENVIADO["$chave"]}" "$chave" >> "$INDEX_TMP"; done
    guarda_enviados "$mem_repo" "$INDEX_TMP"
    rm -f "$INDEX_TMP"
    if [[ "$SO_DAQUI" -gt 0 ]]; then
        echo
        echo "${SO_DAQUI} arquivo(s) voce mudou neste PC e ainda nao enviou. Ficaram como estao. Para enviar: bash sync.sh"
    fi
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
    if [[ -n "$NO_WINDOWS" ]] || command -v pwsh >/dev/null 2>&1; then
        bash "${REPO_ROOT}/skills.sh" install || echo "  AVISO: skills.sh install falhou"
    else
        bash "${REPO_ROOT}/skills.sh" install | sed 's/^/  /' || true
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
