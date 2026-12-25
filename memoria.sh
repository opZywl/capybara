#!/usr/bin/env bash
# memoria.sh - Liga, desliga e mostra o envio das memorias deste PC pro repo capybara-memory
# ligar libera o envio, instala o hook e manda na hora; sem o capybara-memory neste PC, baixa e restaura antes
# Uso: bash memoria.sh [status|ligar|desligar]

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

CFG="${REPO_ROOT}/sources.json"
MEM_REPO="$(get_memory_repo "$REPO_ROOT")"

grava_sync() {
    [[ -f "$CFG" ]] || printf '{\n  "scan_roots": ["%s"],\n  "extra_projects": {}\n}\n' "$(dirname "$REPO_ROOT")" > "$CFG"
    python3 - "$CFG" "$1" <<'PY'
import json, sys
p, ligado = sys.argv[1], sys.argv[2] == '1'
with open(p, encoding='utf-8-sig') as f:
    d = json.load(f)
d['sync'] = ligado
with open(p, 'w', encoding='utf-8') as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
PY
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
            url="$(git -C "$REPO_ROOT" remote get-url origin | sed -E 's#/capybara(\.git)?$#/capybara-memory.git#')"
            echo "Baixando as memorias de ${url} ..."
            git clone "$url" "$MEM_REPO" || { echo "Nao deu pra baixar. Nada foi ligado."; exit 1; }
            : > "$FALTA"
        fi
        grava_sync 1 || { echo "Nao deu pra gravar ${CFG}. Nada foi ligado."; exit 1; }
        if [[ "$(git -C "$MEM_REPO" config --get remote.origin.pushurl)" == "$PUSH_TRAVADO" ]]; then
            git -C "$MEM_REPO" config --unset remote.origin.pushurl
        fi
        git -C "$MEM_REPO" config core.hooksPath hooks
        if [[ -e "$FALTA" || -z "$(git -C "$MEM_REPO" log -1 --format=%h -i --fixed-strings --grep="[${HOSTNAME:-$(hostname)}]")" ]]; then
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
        echo "Uso: bash memoria.sh [status|ligar|desligar]"
        exit 1
        ;;
esac
