#!/usr/bin/env bash
# memoria.sh - Liga, desliga e mostra o envio das memorias deste PC pro repo capybara-memory
# ligar libera o envio, instala o hook e manda na hora; sem o capybara-memory neste PC, baixa e restaura antes
# Uso: bash memoria.sh [status|ligar [endereco do seu repositorio privado]|desligar]

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

CFG="${REPO_ROOT}/sources.json"
MEM_REPO="$(get_memory_repo "$REPO_ROOT")"

grava_sync() {
    pede_python || return 1
    caminho_pra_guardar "$(dirname "$REPO_ROOT")"
    [[ -f "$CFG" ]] || printf '{\n  "scan_roots": ["%s"],\n  "extra_projects": {}\n}\n' "${REPLY//\\//}" > "$CFG"
    "$PYTHON_DAQUI" - "$CFG" "$1" <<'PY'
import json, sys
p, ligado = sys.argv[1], sys.argv[2] == '1'
with open(p, encoding='utf-8-sig') as f:
    d = json.load(f)
d['sync'] = ligado
with open(p, 'w', encoding='utf-8') as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
PY
}

falta_restaurar() {
    local casa="${HOME}/.claude" copia="${MEM_REPO}/backups/global" item f
    le_enviados "$MEM_REPO"
    [[ "${#ENVIADO[@]}" -gt 0 ]] && return 1
    for item in CLAUDE.md skills agents commands; do
        while IFS= read -r -d '' f; do
            [[ -e "${casa}/${f#"$copia"/}" ]] || return 0
        done < <(find "${copia}/${item}" -type f -print0 2>/dev/null)
    done
    return 1
}

mostra() {
    local bloqueio
    echo "Memorias: ${MEM_REPO}$([[ -e "$MEM_REPO/.git" ]] || echo ' (nao existe neste PC)')"
    if bloqueio="$(memoria_bloqueio "$REPO_ROOT")"; then echo "Envio:    parado - ${bloqueio}"; else echo "Envio:    ligado"; fi
    if tem_hook_envio; then echo "Hook:     instalado (envia ao fechar cada sessao)"; else echo "Hook:     nao instalado"; fi
}

case "${1:-status}" in
    ligar)
        FALTA="${MEM_REPO}/.git/capybara-falta-restaurar"
        if [[ ! -e "$MEM_REPO/.git" ]]; then
            url="${2:-}"
            if [[ -z "$url" ]]; then
                url="$(git -C "$REPO_ROOT" remote get-url origin | sed -E 's#/capybara(\.git)?$#/capybara-memory.git#')"
                export GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never
            fi
            echo "Baixando as memorias de ${url} ..."
            if ! git clone -c core.autocrlf=false "$url" "$MEM_REPO"; then
                echo "Nao deu pra baixar. Nada foi ligado."
                echo "Crie no seu GitHub um repositorio privado chamado capybara-memory e rode:"
                echo "  bash memoria.sh ligar https://github.com/SEU-USUARIO/capybara-memory.git"
                exit 1
            fi
            : > "$FALTA"
        fi
        grava_sync 1 || { echo "Nao deu pra gravar ${CFG}. Nada foi ligado."; exit 1; }
        if [[ "$(git -C "$MEM_REPO" config --get remote.origin.pushurl)" == "$PUSH_TRAVADO" ]]; then
            git -C "$MEM_REPO" config --unset remote.origin.pushurl
        fi
        git -C "$MEM_REPO" config core.hooksPath hooks
        if [[ -e "$FALTA" ]] || falta_restaurar || [[ -z "$(git -C "$MEM_REPO" log -1 --format=%h -i --fixed-strings --grep="[${HOSTNAME:-$(hostname)}]")" ]]; then
            echo "Primeira vez neste PC: restaurando as memorias antes do primeiro envio..."
            if ! bash "${REPO_ROOT}/setup.sh"; then
                echo "A restauracao falhou, entao o envio continua desligado. Rode bash memoria.sh ligar de novo."
                git -C "$MEM_REPO" config remote.origin.pushurl "$PUSH_TRAVADO"
                grava_sync 0
                exit 1
            fi
            rm -f "$FALTA"
        fi
        bash "${REPO_ROOT}/install-hook.sh"
        echo
        echo "Mandando o que mudou neste PC..."
        bash "${REPO_ROOT}/sync.sh"
        ec=$?
        echo
        mostra
        exit "$ec"
        ;;
    desligar)
        [[ -e "$MEM_REPO/.git" ]] && git -C "$MEM_REPO" config remote.origin.pushurl "$PUSH_TRAVADO"
        bash "${REPO_ROOT}/uninstall-hook.sh"
        grava_sync 0 || { echo "Nao deu pra gravar ${CFG}."; exit 1; }
        echo
        mostra
        ;;
    status) mostra ;;
    *)
        echo "Uso: bash memoria.sh [status|ligar [endereco]|desligar]"
        exit 1
        ;;
esac
