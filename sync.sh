#!/usr/bin/env bash
# sync.sh - Sincroniza memoria + settings + agents + commands + skills
# de TODOS os projetos Claude (qualquer path) para backups/ do repo capybara-memory.
# Desligado neste PC (memoria.sh desligar): nao copia, nao commita e nao envia nada.
# Mesma logica do sync.ps1. Idempotente. Loga em logs/sync.log.
#
# So mexe na copia no que mudou NESTE PC desde o ultimo envio. A marca de cada arquivo enviado fica em
# ~/.claude/capybara-enviados.txt. PC novo, formatado ou com a copia baixada de novo nao tem a lista: nada e apagado.
#
# Flags: --background --dry-run --no-pull --check-only (--pull-first ja eh o padrao)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-paths.sh
. "${REPO_ROOT}/lib-paths.sh"

CLAUDE_HOME="${HOME}/.claude"
CLAUDE_PROJECTS="${CLAUDE_HOME}/projects"
CLAUDE_SETTINGS="${CLAUDE_HOME}/settings.json"
LOGS_DIR="${REPO_ROOT}/logs"
LOG_FILE="${LOGS_DIR}/sync.log"
MEM_REPO="$(get_memory_repo "$REPO_ROOT")"
BP_ROOT="${MEM_REPO}/backups/projects"
mkdir -p "$LOGS_DIR"

MODE="FG"
DRY_RUN=0
PULL_FIRST=1
CHECK_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --background) MODE="BG" ;;
        --dry-run) DRY_RUN=1 ;;
        --no-pull) PULL_FIRST=0 ;;
        --check-only) CHECK_ONLY=1 ;;
    esac
done
if [[ "$CHECK_ONLY" == "1" ]]; then
    DRY_RUN=1
fi

log() {
    local ts="$(date +'%Y-%m-%d %H:%M:%S')"
    echo "[$ts] [$MODE] $*" >> "$LOG_FILE"
}

if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    [[ "$DRY_RUN" == "1" ]] || log "nao rodou: ${BLOQUEIO}"
    echo "[sync] ${BLOQUEIO}"
    memoria_desligada "$REPO_ROOT" && exit 0
    exit 1
fi

if [[ "$MODE" == "BG" && " $* " != *" --solto "* ]]; then
    nohup bash "${BASH_SOURCE[0]}" "$@" --solto >/dev/null 2>&1 &
    exit 0
fi

grava_enviados() {
    local chave pasta vista
    local -a pastas=()
    mapfile -t pastas < "$PASTAS_VISTAS"
    for chave in "${!ENVIADO[@]}"; do
        vista=0
        for pasta in "${pastas[@]}"; do
            if [[ "$chave" == "$pasta"* ]]; then vista=1; break; fi
        done
        [[ "$vista" == "1" ]] || printf '%s  %s\n' "${ENVIADO["$chave"]}" "$chave" >> "$ENVIADOS_AGORA"
    done
    guarda_enviados "$MEM_REPO" "$ENVIADOS_AGORA"
}

copia_se_mudou() {
    local daqui="$1" copia="$2" chave="$3" marca="$4" marca_copia="$5" dry="$6" pasta_existia="$7" na_copia
    copia_da_chave "$chave"
    na_copia="$REPLY"
    printf '%s  %s\n' "$marca" "$chave" >> "$ENVIADOS_AGORA"
    if [[ "$marca" == "$marca_copia" ]]; then
        echo "$na_copia" >> "$EM_DIA"
        return 1
    fi
    if [[ -n "$marca_copia" ]] && sem_mudanca_aqui "$MEM_REPO" "$chave" "$daqui" "$marca"; then
        echo "$na_copia" >> "$MAIS_NOVOS"
        return 1
    fi
    [[ -z "$marca_copia" && "$pasta_existia" == "1" && "${ENVIADO["$chave"]:-}" == "$marca" ]] && return 1
    echo "$na_copia" >> "$EM_DIA"
    if [[ "$dry" != "1" ]]; then
        mkdir -p "$(dirname "$copia")"
        cp -f "$daqui" "$copia"
    fi
    return 0
}

sync_dir() {
    local src="$1" dst="$2" dry="$3" so_soma="${4:-0}" ignora="${5:-}" viva="${6:-}"
    local pasta="${viva}${dst#"$MEM_REPO"/}/" changes=0 existia=0 rel
    local -A daqui=() copia=()
    [[ "$so_soma" == "0" || -d "$dst" ]] && existia=1
    [[ "$dry" == "1" ]] || mkdir -p "$dst"
    echo "$pasta" >> "$PASTAS_VISTAS"
    le_marcas daqui "$src"
    le_marcas copia "$dst"
    for rel in "${!daqui[@]}"; do
        [[ -n "$ignora" && "$rel" =~ $ignora ]] && continue
        copia_se_mudou "$src/$rel" "$dst/$rel" "${pasta}${rel}" "${daqui["$rel"]}" "${copia["$rel"]:-}" "$dry" "$existia" && changes=$((changes + 1))
    done
    if [[ "$so_soma" == "0" ]]; then
        for rel in "${!copia[@]}"; do
            [[ -e "$src/$rel" || "${ENVIADO["${pasta}${rel}"]:-}" != "${copia["$rel"]}" ]] && continue
            [[ "$dry" == "1" ]] || rm -f "$dst/$rel"
            changes=$((changes + 1))
        done
    fi
    echo "$changes"
}

sync_file() {
    local src="$1" dst="$2" dry="$3" marca_copia="" existia=0
    local chave="${dst#"$MEM_REPO"/}"
    echo "$chave" >> "$PASTAS_VISTAS"
    [[ -f "$dst" ]] && marca_copia="$(marca_de "$dst")"
    [[ -d "$(dirname "$dst")" ]] && existia=1
    if [[ ! -f "$src" ]]; then
        if [[ -n "$marca_copia" && "${ENVIADO["$chave"]:-}" == "$marca_copia" ]]; then
            [[ "$dry" == "1" ]] || rm -f "$dst"
            echo 1; return
        fi
        echo 0; return
    fi
    # Defensivo: strip BOM em JSON (PowerShell Out-File grava com BOM por default)
    if [[ "$src" == *.json && "$(head -c 3 "$src" | od -An -tx1 | tr -d ' \n')" == "efbbbf" ]]; then
        tail -c +4 "$src" > "$SEM_BOM"
        src="$SEM_BOM"
    fi
    if copia_se_mudou "$src" "$dst" "$chave" "$(marca_de "$src")" "$marca_copia" "$dry" "$existia"; then echo 1; else echo 0; fi
}

TRAVA="${LOGS_DIR}/sync.lock.d"
PENDENTE="${LOGS_DIR}/sync.pending"

pegar_trava() {
    mkdir "$TRAVA" 2>/dev/null || return 1
    echo "$$ $(date +%s)" > "$TRAVA/info"
}

trava_velha() {
    local dono="" desde=""
    read -r dono desde < "$TRAVA/info" 2>/dev/null
    if [[ -n "$dono" ]] && ! kill -0 "$dono" 2>/dev/null; then echo "pid $dono morto"; return 0; fi
    if [[ -n "$(find "$TRAVA" -maxdepth 0 -mmin +30 2>/dev/null)" ]]; then echo "pid ${dono:-?} ha mais de 30 min"; return 0; fi
    return 1
}

if [[ "$DRY_RUN" == "0" && " $* " != *" --passada "* ]]; then
    if ! pegar_trava; then
        touch "$PENDENTE"
        if velha="$(trava_velha)"; then
            log "AVISO trava velha (${velha}), assumida"
            rm -rf "$TRAVA"
        fi
        if ! pegar_trava; then
            log "ocupado: outro sync em andamento, nova passada marcada"
            echo "[sync] Outro sync em andamento; ele faz mais uma passada no fim."
            exit 0
        fi
    fi
    trap '[[ "$(cut -d" " -f1 "$TRAVA/info" 2>/dev/null)" == "$$" ]] && rm -rf "$TRAVA"' EXIT
    passadas=0
    ec=0
    while :; do
        rm -f "$PENDENTE"
        bash "${BASH_SOURCE[0]}" "$@" --passada
        ec=$?
        passadas=$((passadas + 1))
        [[ -f "$PENDENTE" && "$passadas" -lt 3 ]] || break
    done
    exit "$ec"
fi

resolve_conflito() {
    local guarda
    guarda="conflito-$(date '+%Y%m%d-%H%M%S')"
    git rebase --abort >/dev/null 2>&1
    if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then git stash push -q -m "$guarda" >/dev/null 2>&1; fi
    git branch "$guarda" >/dev/null 2>&1 && git reset -q --hard origin/main >/dev/null 2>&1 && echo "$guarda"
}

envia_pendente() {
    git -C "$MEM_REPO" rev-parse --verify -q HEAD >/dev/null || return 0
    if git -C "$MEM_REPO" rev-parse --verify -q origin/main >/dev/null; then
        [[ "$(git -C "$MEM_REPO" rev-list --count origin/main..HEAD)" == "0" ]] && return 0
    fi
    if ! git -C "$MEM_REPO" push origin HEAD:main >/dev/null 2>&1; then
        log "ERRO push (commit local mantido)"
        echo "[sync] Push falhou (commit local mantido)."
        return 1
    fi
    log "push OK"
}

termina_envio() {
    envia_pendente || exit 1
    grava_enviados
}

if [[ "$PULL_FIRST" == "1" && "$DRY_RUN" == "0" && "$CHECK_ONLY" == "0" ]]; then
    (
        cd "$MEM_REPO"
        if ! git pull --rebase --autostash origin main >/dev/null 2>&1; then
            log "AVISO pull --rebase falhou"
            if [[ -d "$(git rev-parse --git-path rebase-merge)" || -d "$(git rev-parse --git-path rebase-apply)" ]] && guarda="$(resolve_conflito)"; then
                log "conflito com o GitHub: recomecei do origin/main, commits daqui guardados em ${guarda}"
                echo "[sync] As memorias daqui e do GitHub mudaram ao mesmo tempo. Parti da versao do GitHub e copiei as daqui por cima."
                echo "[sync] Os commits que so existiam aqui ficaram no ramo ${guarda} do capybara-memory."
            elif ramos="$(git ls-remote --heads origin 2>/dev/null)" && [[ -z "$ramos" ]]; then
                log "repositorio ainda vazio no GitHub"
            else
                echo "[sync] pull --rebase falhou, continuando."
            fi
        else
            log "pull --rebase OK"
        fi
    )
fi

UPDATED=()
PASTAS_VISTAS="$(mktemp)"
ENVIADOS_AGORA="$(mktemp)"
MAIS_NOVOS="$(mktemp)"
EM_DIA="$(mktemp)"
SEM_BOM="$(mktemp)"
trap 'rm -f "$PASTAS_VISTAS" "$ENVIADOS_AGORA" "$MAIS_NOVOS" "$EM_DIA" "$SEM_BOM"' EXIT
le_enviados "$MEM_REPO"
carrega_indice "$REPO_ROOT"
SELF_NAME="${REPO_ROOT##*/}"

shopt -s nullglob
for ed in "$CLAUDE_PROJECTS"/{[A-Za-z]-,}-*/; do
    encoded="${ed%/}"
    encoded="${encoded##*/}"
    src_memory="${ed}memory"
    has_memory=0
    if [[ -d "$src_memory" && -n "$(find "$src_memory" -type f 2>/dev/null | head -1)" ]]; then has_memory=1; fi

    acha_projeto "$encoded"
    proj_name="$PROJ_NOME"
    src_path="$PROJ_FONTE"
    codigo_comparavel "$encoded"
    codigo="$REPLY"
    viva="${codigo}|"

    # Detectar se eh o proprio repo capybara (este ou outro clone dele)
    is_self=0
    if [[ "${proj_name,,}" == "${SELF_NAME,,}" ]]; then is_self=1; fi
    if [[ -n "$src_path" && ( "$src_path" -ef "$REPO_ROOT" || -f "$src_path/capybara.cmd" ) ]]; then is_self=1; fi

    if [[ "$has_memory" == "1" && ( -n "$src_path" || ! -f "${BP_ROOT}/${proj_name}/SOURCE.txt" ) ]]; then
        dst_memory="${BP_ROOT}/${proj_name}/memory"
        nova=0
        [[ -d "$dst_memory" ]] || nova=1
        gerado=0
        indice_gerado "${src_memory}/MEMORY.md" && gerado=1
        ignora=""
        if [[ "$is_self" == "1" || "$gerado" == "1" ]]; then
            ignora="$(padrao_consolidada "$BP_ROOT")" || ignora='^$'
            if [[ "$gerado" == "1" ]]; then ignora+='|^MEMORY\.md$'; fi
        fi
        changes="$(sync_dir "$src_memory" "$dst_memory" "$DRY_RUN" 1 "$ignora" "$viva")"
        [[ "$changes" -gt 0 ]] && UPDATED+=("${proj_name}/memory (${changes} arquivos)")
        if [[ "$nova" == "1" && "$DRY_RUN" == "0" ]]; then
            echo "[sync] Projeto novo: ${proj_name}"
            folha="${src_path##*/}"
            if [[ -z "$src_path" ]]; then
                echo "  Nao achei a pasta dele, entao as skills e os agentes ficam de fora. Para incluir: bash add-project.sh <caminho>"
            elif [[ "${folha,,}" != "${proj_name,,}" && -n "${COPIAS["${folha,,}"]:-}" ]] && ! acha_local "$folha"; then
                echo "  A copia ${folha} e de uma pasta que nao esta neste PC. Se for o mesmo projeto: bash add-project.sh \"${src_path}\" --nome ${folha}"
            fi
        elif [[ "$changes" -gt 0 && -z "$src_path" ]]; then
            echo "  ${proj_name}: nao achei a pasta dele, entao as skills e os agentes ficam de fora."
        fi
    fi

    # Pra o proprio repo: so capturamos memory. Skills/agents/commands ja sao tracked, nao duplicar.
    if [[ "$is_self" == "1" ]]; then continue; fi

    # Registra em SOURCE.txt a pasta do projeto, se o que esta la ainda nao leva ate ela
    if [[ -n "$src_path" && -d "$src_path" ]]; then
        leva=""
        if [[ -f "${BP_ROOT}/${proj_name}/SOURCE.txt" ]] && acha_local "$proj_name" sem_extra; then
            codigo_da_pasta "$LOCAL"
            leva="$REPLY"
        fi
        if [[ "$leva" != "$codigo" ]]; then
            if [[ "$DRY_RUN" == "0" ]]; then
                mkdir -p "${BP_ROOT}/${proj_name}"
                caminho_pra_guardar "$src_path"
                printf '%s' "$REPLY" > "${BP_ROOT}/${proj_name}/SOURCE.txt"
                COPIAS["${proj_name,,}"]="$proj_name"
                FONTE_DA_COPIA["${proj_name,,}"]="$src_path"
            fi
            UPDATED+=("${proj_name}/SOURCE.txt")
        fi
    fi

    if [[ -n "$src_path" ]]; then
        for sub in skills agents commands; do
            src_sub="${src_path}/.claude/${sub}"
            [[ -d "$src_sub" ]] || continue
            dst_sub="${BP_ROOT}/${proj_name}/${sub}"
            [[ -z "$(find -H "$src_sub" -type f 2>/dev/null | head -1)" && ! -d "$dst_sub" ]] && continue
            if is_tracked_upstream "$src_path" ".claude/${sub}"; then continue; fi
            changes="$(sync_dir "$src_sub" "$dst_sub" "$DRY_RUN" 0 "" "$viva")"
            [[ "$changes" -gt 0 ]] && UPDATED+=("${proj_name}/${sub} (${changes} arquivos)")
        done
    fi
done
shopt -u nullglob

# Globais
if [[ -f "$CLAUDE_SETTINGS" ]]; then
    c="$(sync_file "$CLAUDE_SETTINGS" "${MEM_REPO}/backups/global/settings.json" "$DRY_RUN")"
    [[ "$c" -gt 0 ]] && UPDATED+=("global/settings.json")
fi
c="$(sync_file "${CLAUDE_HOME}/CLAUDE.md" "${MEM_REPO}/backups/global/CLAUDE.md" "$DRY_RUN")"
[[ "$c" -gt 0 ]] && UPDATED+=("global/CLAUDE.md")
for sub in skills agents commands; do
    src="${CLAUDE_HOME}/${sub}"
    dst="${MEM_REPO}/backups/global/${sub}"
    if [[ -d "$src" ]]; then
        if [[ -d "$dst" || -n "$(find -H "$src" -type f 2>/dev/null | head -1)" ]]; then
            changes="$(sync_dir "$src" "$dst" "$DRY_RUN")"
            [[ "$changes" -gt 0 ]] && UPDATED+=("global/${sub} (${changes} arquivos)")
        fi
    elif [[ -d "$dst" ]]; then
        changes="$(sync_dir "$src" "$dst" "$DRY_RUN")"
        [[ "$changes" -gt 0 ]] && UPDATED+=("global/${sub} (removido)")
    fi
done

novos="$(LC_ALL=C comm -23 <(grep -vxF backups/global/settings.json "$MAIS_NOVOS" | LC_ALL=C sort -u) <(LC_ALL=C sort -u "$EM_DIA") | wc -l | tr -d ' ')"
if [[ "$novos" -gt 0 ]]; then
    [[ "$DRY_RUN" == "1" ]] || log "${novos} arquivo(s) com versao mais nova, vinda de outro PC"
    echo "[sync] ${novos} arquivo(s) mudaram em outro PC e aqui continuam na versao antiga. Para trazer: bash update.sh"
fi

if [[ "$CHECK_ONLY" == "1" ]]; then
    if [[ ${#UPDATED[@]} -eq 0 ]]; then
        echo "[check] OK - tudo sincronizado."
        exit 0
    fi
    echo "[check] Drift detectado:"
    for u in "${UPDATED[@]}"; do echo "  - $u"; done
    exit 1
fi

if [[ "$DRY_RUN" == "1" ]]; then
    if [[ ${#UPDATED[@]} -eq 0 ]]; then
        echo "[dry-run] Nada novo."
    else
        echo "[dry-run] Faria:"
        for u in "${UPDATED[@]}"; do echo "  - $u"; done
    fi
    exit 0
fi

while IFS= read -r -d '' sobra; do
    rm -rf "$sobra"
    git -C "$MEM_REPO" rm -q --cached -- "${sobra%/.git}" >/dev/null 2>&1 \
        && git -C "$MEM_REPO" commit -q -m "sync: (memoria) troca o ponteiro de uma pasta clonada pelos arquivos dela" >/dev/null 2>&1
done < <(find "${MEM_REPO}/backups" -mindepth 2 -name .git -prune -print0 2>/dev/null)

if [[ ${#UPDATED[@]} -eq 0 && -n "$(git -C "$MEM_REPO" status --porcelain -- backups/ 2>/dev/null)" ]]; then
    UPDATED+=("mudancas de um envio que parou antes do commit")
fi

if [[ ${#UPDATED[@]} -eq 0 ]]; then
    termina_envio
    log "no-op"
    echo "[sync] Nada novo pra sincronizar."
    exit 0
fi

log "detectado: $(IFS=';'; echo "${UPDATED[*]}")"
echo "[sync] Atualizados:"
for u in "${UPDATED[@]}"; do echo "  - $u"; done

cd "$MEM_REPO"
if ! erro="$(git add -- backups/ 2>&1)"; then
    log "ERRO git add: ${erro}"
    echo "[sync] O git add falhou, nada foi enviado: ${erro}"
    exit 1
fi
if [[ -z "$(git diff --cached --name-only -- backups/)" ]]; then
    termina_envio
    log "no-op apos git add"
    echo "[sync] Sem mudancas no git apos add."
    exit 0
fi

count=${#UPDATED[@]}
bullets=""
for u in "${UPDATED[@]}"; do bullets+="- ${u}"$'\n'; done
host_name="${HOSTNAME:-$(hostname)}"
msg="sync: (memoria) [${host_name}] atualiza backup de ${count} item(s)"$'\n\n'"${bullets}"

if ! git commit -m "$msg" -- backups/ >/dev/null 2>&1; then
    log "ERRO commit"
    echo "[sync] Commit falhou."
    exit 1
fi
log "commit OK"
termina_envio
echo "[sync] Commit + push OK."
