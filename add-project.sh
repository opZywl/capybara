#!/usr/bin/env bash
# add-project.sh - Adiciona path em sources.json
#
# Uso:
#   bash add-project.sh <path>             adiciona como extra_project
#   bash add-project.sh <path> --root      adiciona como scan_root (varre filhos)
#   bash add-project.sh <path> --watch     adiciona em scan_root + discovery.scan_paths
#   bash add-project.sh <path> --no-sync   pula sync apos adicionar

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_CFG="${REPO_ROOT}/sources.json"

AS_ROOT=0
AS_WATCH=0
NO_SYNC=0
INPUT=""
for arg in "$@"; do
    case "$arg" in
        --root) AS_ROOT=1 ;;
        --watch) AS_WATCH=1 ;;
        --no-sync) NO_SYNC=1 ;;
        *) [[ -z "$INPUT" ]] && INPUT="$arg" ;;
    esac
done

if [[ -z "$INPUT" ]]; then
    echo "Uso:"
    echo "  bash add-project.sh <path>             adiciona como extra_project"
    echo "  bash add-project.sh <path> --root      adiciona como scan_root"
    echo "  bash add-project.sh <path> --watch     adiciona em scan_root + discovery.scan_paths"
    echo "  bash add-project.sh <path> --no-sync   pula sync apos adicionar"
    exit 1
fi

if [[ ! -d "$INPUT" ]]; then
    echo "ERRO: path nao existe: $INPUT"
    exit 1
fi
ABS="$(cd "$INPUT" && pwd)"

if [[ ! -f "$SRC_CFG" ]]; then
    printf '{"scan_roots": ["%s"], "extra_projects": {}}\n' "$(dirname "$REPO_ROOT")" > "$SRC_CFG"
fi

if [[ "$AS_WATCH" == "1" || "$AS_ROOT" == "1" ]]; then
    python3 -c "
import json, sys
p, abs_path, as_watch = sys.argv[1], sys.argv[2], sys.argv[3] == '1'
with open(p, encoding='utf-8-sig') as f: d = json.load(f)
roots = d.setdefault('scan_roots', [])
if abs_path not in roots: roots.append(abs_path)
if as_watch:
    disc = d.setdefault('discovery', {})
    scan = disc.setdefault('scan_paths', [])
    if abs_path not in scan: scan.append(abs_path)
with open(p, 'w', encoding='utf-8') as f: json.dump(d, f, indent=2)
" "$SRC_CFG" "$ABS" "$AS_WATCH"
    echo "Adicionado em scan_roots: $ABS"
    [[ "$AS_WATCH" == "1" ]] && echo "Adicionado em discovery.scan_paths: $ABS"
else
    name="$(basename "$ABS")"
    python3 -c "
import json, sys
p, name, abs_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(p, encoding='utf-8-sig') as f: d = json.load(f)
d.setdefault('extra_projects', {})[name] = abs_path
with open(p, 'w', encoding='utf-8') as f: json.dump(d, f, indent=2)
" "$SRC_CFG" "$name" "$ABS"
    echo "Adicionado em extra_projects: $name -> $ABS"
fi

if [[ "$NO_SYNC" == "0" ]]; then
    echo
    echo "sources.json atualizado. Rodando sync..."
    bash "${REPO_ROOT}/sync.sh"
fi
