#!/usr/bin/env bash
# add-project.sh - Adiciona path em sources.json
#
# Uso:
#   bash add-project.sh <path>             adiciona como extra_project
#   bash add-project.sh <path> --nome <n>  usa a copia chamada <n> (junta com a de outro PC, ou de antes de mudar a pasta de lugar)
#   bash add-project.sh <path> --root      adiciona como scan_root (varre filhos)
#   bash add-project.sh <path> --watch     adiciona em scan_root + discovery.scan_paths
#   bash add-project.sh <path> --no-sync   pula sync apos adicionar

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"
SRC_CFG="${REPO_ROOT}/sources.json"

AS_ROOT=0
AS_WATCH=0
NO_SYNC=0
INPUT=""
NOME=""
NOME_RUIM=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --root) AS_ROOT=1 ;;
        --watch) AS_WATCH=1 ;;
        --no-sync) NO_SYNC=1 ;;
        --nome)
            NOME="${2:-}"
            [[ "$NOME" =~ ^[^-/\\:*?\"\<\>\|][^/\\:*?\"\<\>\|]*$ ]] || NOME_RUIM=1
            if [[ $# -gt 1 ]]; then shift; fi
            ;;
        *) if [[ -z "$INPUT" ]]; then INPUT="$1"; fi ;;
    esac
    shift
done

if [[ -z "$INPUT" || "$NOME_RUIM" == "1" ]]; then
    echo "Uso:"
    echo "  bash add-project.sh <path>             adiciona como extra_project"
    echo "  bash add-project.sh <path> --nome <n>  usa a copia chamada <n>, de outro PC ou de antes de mudar a pasta de lugar"
    echo "  bash add-project.sh <path> --root      adiciona como scan_root"
    echo "  bash add-project.sh <path> --watch     adiciona em scan_root + discovery.scan_paths"
    echo "  bash add-project.sh <path> --no-sync   pula sync apos adicionar"
    exit 1
fi

if [[ ! -d "$INPUT" ]]; then
    echo "ERRO: path nao existe: $INPUT"
    exit 1
fi
if [[ -n "$NO_WINDOWS" ]]; then
    ABS="$(cd "$INPUT" && pwd -W)"
    ABS="${ABS//\//\\}"
else
    ABS="$(cd "$INPUT" && pwd -P)"
fi
pede_python || exit 1

if sources_quebrado "$REPO_ROOT"; then
    echo "ERRO: sources.json invalido, nada foi mudado. Conserte o arquivo e rode de novo: $SRC_CFG"
    exit 1
fi

carrega_indice "$REPO_ROOT"
if [[ "$AS_WATCH" == "0" && "$AS_ROOT" == "0" ]]; then
    codigo_da_pasta "$ABS"
    CODIGO="$REPLY"
    if [[ -z "$NOME" ]]; then
        acha_projeto "$(encode_name "$ABS")"
        NOME="$PROJ_NOME"
    fi
    if acha_local "$NOME" so_copia; then
        codigo_da_pasta "$LOCAL"
        if [[ "$REPLY" != "$CODIGO" ]]; then
            echo "ERRO: $NOME ja e o nome de $LOCAL. Escolha outro: bash add-project.sh \"$ABS\" --nome <nome>"
            exit 1
        fi
    fi
fi

caminho_pra_guardar "${SCAN_ROOTS[0]}"
"$PYTHON_DAQUI" - "$SRC_CFG" "$ABS" "$REPLY" "$AS_ROOT" "$AS_WATCH" "$NOME" <<'PY'
import json, os, re, sys

cfg, pasta, raiz, como_raiz, vigia, nome = sys.argv[1:]

def igual(a, b):
    a, b = (str(x).replace('\\', '/').rstrip('/') for x in (a, b))
    return a == b or (re.match('[A-Za-z]:', b) is not None and a.lower() == b.lower())

def diz(texto):
    sys.stdout.buffer.write((texto + '\n').encode())

def soma(lista, onde):
    if any(igual(x, pasta) for x in lista):
        diz(f'Ja existia em {onde}: {pasta}')
    else:
        lista.append(pasta)
        diz(f'Adicionado em {onde}: {pasta}')

d = {'scan_roots': [raiz], 'extra_projects': {}}
if os.path.exists(cfg):
    with open(cfg, encoding='utf-8-sig') as f:
        d = json.load(f)
if '1' in (como_raiz, vigia):
    raizes = d.get('scan_roots') or []
    d['scan_roots'] = [raizes] if isinstance(raizes, str) else raizes
    soma(d['scan_roots'], 'scan_roots')
    if vigia == '1':
        soma(d.setdefault('discovery', {}).setdefault('scan_paths', []), 'discovery.scan_paths')
else:
    extras = d.get('extra_projects') or {}
    d['extra_projects'] = {n: p for n, p in extras.items() if n.lower() != nome.lower() and not igual(p, pasta)}
    d['extra_projects'][nome] = pasta
    diz(f'Adicionado em extra_projects: {nome} -> {pasta}')
with open(cfg, 'w', encoding='utf-8') as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
PY

if [[ "$NO_SYNC" == "0" ]]; then
    echo
    echo "sources.json atualizado. Rodando sync..."
    bash "${REPO_ROOT}/sync.sh"
fi
