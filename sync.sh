#!/usr/bin/env bash
# sync.sh - Sincroniza memoria + settings + agents + commands + skills
# de TODOS os projetos Claude (qualquer path) para backups/ do repo capybara-memory.
# Desligado neste PC (memoria.sh desligar): nao copia, nao commita e nao envia nada.
# Mesma logica do sync.ps1. Idempotente. Loga em logs/sync.log.
#
# So apaga da copia o que este PC ja mandou e nao tem mais. A lista fica em ~/.claude/capybara-enviados.txt:
# PC novo ou formatado nao tem a lista, entao nao apaga nada.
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
ENVIADOS="${CLAUDE_HOME}/capybara-enviados.txt"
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

ja_mandou() { grep -qsxF -- "$1" "$ENVIADOS"; }

grava_enviados() {
    [[ -d "$CLAUDE_HOME" ]] || return 0
    if [[ -f "$ENVIADOS" ]]; then
        awk 'FILENAME == ARGV[1] { vistas[$0]; next } { for (v in vistas) if (index($0, v) == 1) next; print }' "$PASTAS_VISTAS" "$ENVIADOS" >> "$ENVIADOS_AGORA"
    fi
    LC_ALL=C sort -u "$ENVIADOS_AGORA" > "${ENVIADOS}.novo" && mv -f "${ENVIADOS}.novo" "$ENVIADOS"
}

sync_dir() {
    local src="$1"
    local dst="$2"
    local dry="$3"
    local so_soma="${4:-0}"
    local ignora="${5:-}"
    if [[ "$dry" != "1" ]]; then mkdir -p "$dst"; fi
    local changes=0
    local pasta="${dst#"$MEM_REPO"/}/"
    [[ "$so_soma" == "0" ]] && echo "$pasta" >> "$PASTAS_VISTAS"
    while IFS= read -r -d '' f; do
        local rel="${f#$src/}"
        local dstf="$dst/$rel"
        [[ -n "$ignora" && "$rel" =~ $ignora ]] && continue
        [[ "$so_soma" == "0" ]] && printf '%s\n' "${pasta}${rel}" >> "$ENVIADOS_AGORA"
        if [[ ! -f "$dstf" ]] || ! cmp -s "$f" "$dstf"; then
            if [[ "$dry" != "1" ]]; then
                mkdir -p "$(dirname "$dstf")"
                cp -f "$f" "$dstf"
            fi
            changes=$((changes + 1))
        fi
    done < <(find "$src" \( -name .staging -o -name .trash -o -name synced \) -prune -o -type f -print0 2>/dev/null)
    if [[ "$so_soma" == "0" && -d "$dst" ]]; then
        while IFS= read -r -d '' f; do
            local rel="${f#$dst/}"
            if [[ ! -f "$src/$rel" ]] && ja_mandou "${pasta}${rel}"; then
                if [[ "$dry" != "1" ]]; then rm -f "$f"; fi
                changes=$((changes + 1))
            fi
        done < <(find "$dst" \( -name .staging -o -name .trash -o -name synced \) -prune -o -type f -print0 2>/dev/null)
    fi
    echo "$changes"
}

sync_file() {
    local src="$1"
    local dst="$2"
    local dry="$3"
    local chave="${dst#"$MEM_REPO"/}"
    echo "$chave" >> "$PASTAS_VISTAS"
    if [[ ! -f "$src" ]]; then
        if [[ -f "$dst" ]] && ja_mandou "$chave"; then
            if [[ "$dry" != "1" ]]; then rm -f "$dst"; fi
            echo 1; return
        fi
        echo 0; return
    fi
    echo "$chave" >> "$ENVIADOS_AGORA"
    if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then
        echo 0; return
    fi
    if [[ "$dry" != "1" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -f "$src" "$dst"
        # Defensivo: strip BOM em JSON (PowerShell Out-File grava com BOM por default)
        if [[ "$dst" == *.json ]] && [[ "$(head -c 3 "$dst" | od -An -tx1 | tr -d ' \n')" == "efbbbf" ]]; then
            tail -c +4 "$dst" > "$dst.tmp" && mv -f "$dst.tmp" "$dst"
        fi
    fi
    echo 1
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
trap 'rm -f "$PASTAS_VISTAS" "$ENVIADOS_AGORA"' EXIT

mapfile -t SCAN_ROOTS < <(read_scan_roots "$REPO_ROOT")

shopt -s nullglob
for ed in "$CLAUDE_PROJECTS"/{[A-Za-z]-,}-*/; do
    encoded="$(basename "$ed")"
    src_memory="${ed}memory"
    has_memory=0
    if [[ -d "$src_memory" ]]; then
        if [[ -n "$(find "$src_memory" -maxdepth 1 -type f 2>/dev/null | head -1)" ]]; then
            has_memory=1
        fi
    fi

    info="$(get_project_name "$encoded" "$REPO_ROOT" "${SCAN_ROOTS[@]}")"
    proj_name="${info%%|*}"
    src_path="${info#*|}"

    # Detectar se eh o proprio repo capybara
    self_name="$(basename "$REPO_ROOT")"
    is_self=0
    if [[ -n "$src_path" && "$(realpath "$src_path" 2>/dev/null || echo "$src_path")" == "$(realpath "$REPO_ROOT" 2>/dev/null || echo "$REPO_ROOT")" ]]; then is_self=1; fi
    if [[ "$proj_name" == "$self_name" ]]; then is_self=1; fi

    if [[ "$has_memory" == "1" ]]; then
        dst_memory="${BP_ROOT}/${proj_name}/memory"
        consolidada=""
        [[ "$is_self" == "1" ]] && consolidada="$(padrao_consolidada "$BP_ROOT")"
        changes="$(sync_dir "$src_memory" "$dst_memory" "$DRY_RUN" 1 "$consolidada")"
        [[ "$changes" -gt 0 ]] && UPDATED+=("${proj_name}/memory (${changes} arquivos)")
        if [[ -n "$src_path" ]]; then
            src_meta="${BP_ROOT}/${proj_name}/SOURCE.txt"
            source_changed=0
            if [[ ! -f "$src_meta" ]]; then
                source_changed=1
            elif [[ "$(tr -d '\r\n' < "$src_meta")" != "$src_path" ]]; then
                source_changed=1
            fi
            if [[ "$source_changed" == "1" ]]; then
                if [[ "$DRY_RUN" == "0" ]]; then
                    mkdir -p "${BP_ROOT}/${proj_name}"
                    echo "$src_path" > "$src_meta"
                fi
                UPDATED+=("${proj_name}/SOURCE.txt")
            fi
        fi
    fi

    # Pra o proprio repo: so capturamos memory + SOURCE.txt. Skills/agents/commands ja sao tracked, nao duplicar.
    if [[ "$is_self" == "1" ]]; then continue; fi

    if [[ -n "$src_path" ]]; then
        for sub in skills agents commands; do
            src_sub="${src_path}/.claude/${sub}"
            [[ -d "$src_sub" ]] || continue
            [[ -z "$(find "$src_sub" -type f 2>/dev/null | head -1)" ]] && continue
            if is_tracked_upstream "$src_path" ".claude/${sub}"; then continue; fi
            dst_sub="${BP_ROOT}/${proj_name}/${sub}"
            changes="$(sync_dir "$src_sub" "$dst_sub" "$DRY_RUN")"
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
        if [[ -n "$(find "$src" -type f 2>/dev/null | head -1)" ]]; then
            changes="$(sync_dir "$src" "$dst" "$DRY_RUN")"
            [[ "$changes" -gt 0 ]] && UPDATED+=("global/${sub} (${changes} arquivos)")
        fi
    elif [[ -d "$dst" ]]; then
        changes="$(sync_dir "$src" "$dst" "$DRY_RUN")"
        [[ "$changes" -gt 0 ]] && UPDATED+=("global/${sub} (removido)")
    fi
done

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

grava_enviados
if [[ ${#UPDATED[@]} -eq 0 && -n "$(git -C "$MEM_REPO" status --porcelain -- backups/ 2>/dev/null)" ]]; then
    UPDATED+=("mudancas de um envio que parou antes do commit")
fi

if [[ ${#UPDATED[@]} -eq 0 ]]; then
    envia_pendente || exit 1
    log "no-op"
    echo "[sync] Nada novo pra sincronizar."
    exit 0
fi

log "detectado: $(IFS=';'; echo "${UPDATED[*]}")"
echo "[sync] Atualizados:"
for u in "${UPDATED[@]}"; do echo "  - $u"; done

cd "$MEM_REPO"
git add -- backups/ >/dev/null 2>&1 || true
if [[ -z "$(git diff --cached --name-only -- backups/)" ]]; then
    envia_pendente || exit 1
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
envia_pendente || exit 1
echo "[sync] Commit + push OK."
