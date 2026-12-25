#!/usr/bin/env bash
# lib-paths.sh - Helpers compartilhados (source este arquivo).

codifica_nome() {
    local fora='[^ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789]'
    [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" == *[Uu][Tt][Ff]* ]] || local LC_ALL=C.UTF-8
    printf '%s' "${1//$fora/-}"
}

encode_name() {
    local p="$1"
    if [[ "$p" =~ ^([A-Za-z]):(.*)$ ]]; then
        echo "${BASH_REMATCH[1],,}-$(codifica_nome "${BASH_REMATCH[2]}")"
    elif [[ "$p" =~ ^/([a-zA-Z])/(.*)$ ]]; then
        echo "${BASH_REMATCH[1],,}--$(codifica_nome "${BASH_REMATCH[2]}")"
    else
        codifica_nome "$p"
        echo
    fi
}

find_path_by_encoded() {
    local dir="${1%/}" resto="$2"
    if [[ -z "$resto" ]]; then
        echo "${dir:-/}"
        return 0
    fi
    local filho codigo tamanho achado candidatos=()
    while IFS= read -r -d '' filho; do
        codigo="$(codifica_nome "${filho##*/}")"
        if [[ "${codigo,,}" == "${resto,,}" ]]; then
            echo "$filho"
            return 0
        fi
        [[ "${resto,,}" == "${codigo,,}-"* ]] && candidatos+=("${#codigo}|${filho}")
    done < <(find "${dir:-/}" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null)
    [[ ${#candidatos[@]} -eq 0 ]] && return 1
    while IFS='|' read -r tamanho filho; do
        achado="$(find_path_by_encoded "$filho" "${resto:$((tamanho + 1))}")" && { echo "$achado"; return 0; }
    done < <(printf '%s\n' "${candidatos[@]}" | sort -t'|' -k1,1nr)
    return 1
}

resolve_encoded_path() {
    if [[ "$1" == -* && ! -d /c ]]; then
        find_path_by_encoded "" "${1#-}"
        return
    fi
    [[ "$1" =~ ^([A-Za-z])--(.*)$ ]] || return 1
    local drive="${BASH_REMATCH[1],,}" resto="${BASH_REMATCH[2]}"
    [[ -d "/${drive}" ]] || return 1
    find_path_by_encoded "/${drive}" "$resto"
}

find_projeto_local() {
    local nome="$1" pasta="$2" guardado extra root
    shift 2
    if [[ -f "${pasta}/SOURCE.txt" ]]; then
        guardado="$(tr -d '\r\n' < "${pasta}/SOURCE.txt")"
        [[ -n "$guardado" && -d "$guardado" ]] && { echo "$guardado"; return 0; }
    fi
    extra="$(python3 -c "import json,sys; d=json.load(open(sys.argv[1], encoding='utf-8-sig')); sys.stdout.buffer.write(str(d.get('extra_projects', {}).get(sys.argv[2], '')).encode())" "${REPO_ROOT}/sources.json" "$nome" 2>/dev/null || true)"
    [[ -n "$extra" && -d "$extra" ]] && { echo "$extra"; return 0; }
    for root in "$@"; do
        [[ -d "${root}/${nome}" ]] && { echo "${root}/${nome}"; return 0; }
    done
    return 1
}

get_memory_repo() {
    local dir
    dir="$(sed -nE 's/.*"memory_repo"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' "$1/sources.json" 2>/dev/null | head -1 | sed 's#\\\\#/#g')"
    [[ -n "$dir" ]] || dir="$(dirname "$1")/capybara-memory"
    echo "${dir%/}"
}

PUSH_TRAVADO="envio-de-memorias-desligado-neste-pc"

memoria_desligada() {
    grep -qiE '"sync"[[:space:]]*:[[:space:]]*"?(false|0|nao|no|off|desligado)"?[[:space:]]*([,}]|$)' "$1/sources.json" 2>/dev/null && return 0
    grep -qsF "$PUSH_TRAVADO" "$(get_memory_repo "$1")/.git/config"
}

sources_quebrado() {
    [[ -f "$1/sources.json" ]] || return 1
    grep -q '{' "$1/sources.json" || return 0
    python3 -c 'import json, sys
try:
    json.load(open(sys.argv[1], encoding="utf-8-sig"))
except ValueError:
    sys.exit(3)' "$1/sources.json" 2>/dev/null
    [[ $? -eq 3 ]]
}

grava_hook_envio() {
    python3 - "${HOME}/.claude/settings.json" "${1:-}" <<'PY'
import json, re, sys

caminho, comando = sys.argv[1], sys.argv[2]
try:
    with open(caminho, encoding='utf-8-sig') as f:
        d = json.load(f)
except ValueError as e:
    sys.exit(f'ERRO: {caminho} nao eh JSON valido, nada foi mudado ({e})')

def nosso(h):
    return isinstance(h, dict) and re.search(r'sync\.(cmd|sh).*--background', str(h.get('command', '')))

hooks = d.setdefault('hooks', {})
antes = hooks.get('SessionEnd') or []
fica = []
for entrada in antes if isinstance(antes, list) else [antes]:
    if nosso(entrada):
        continue
    if isinstance(entrada, dict) and any(nosso(h) for h in entrada.get('hooks') or []):
        entrada['hooks'] = [h for h in entrada['hooks'] if not nosso(h)]
        if not entrada['hooks']:
            continue
    fica.append(entrada)
if comando:
    fica.append({'matcher': '.*', 'hooks': [{'type': 'command', 'command': comando, 'timeout': 15}]})
if fica:
    hooks['SessionEnd'] = fica
else:
    hooks.pop('SessionEnd', None)
if not hooks:
    d.pop('hooks')
with open(caminho, 'w', encoding='utf-8') as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
PY
}

tem_hook_envio() {
    grep -qsE 'sync\.(cmd|sh).{0,4}[[:space:]]--background' "${HOME}/.claude/settings.json"
}

memoria_bloqueio() {
    local mem
    mem="$(get_memory_repo "$1")"
    if memoria_desligada "$1"; then
        echo "memorias desligadas neste PC. Pra ligar: bash memoria.sh ligar"
    elif sources_quebrado "$1"; then
        echo "sources.json invalido: conserte o arquivo antes de sincronizar"
    elif [[ ! -e "$mem/.git" ]]; then
        echo "repositorio de memorias nao encontrado em $mem. Pra baixar e ligar: bash memoria.sh ligar"
    else
        return 1
    fi
}

backup_projects() {
    local bp
    bp="$(get_memory_repo "$1")/backups/projects"
    if [[ ! -d "$bp" ]]; then
        echo "Memorias nao encontradas em $bp. Pra baixar e ligar: bash memoria.sh ligar" >&2
        return 1
    fi
    echo "$bp"
}

padrao_consolidada() {
    local nomes
    nomes="$(find "$1" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sed -E 's#.*/##; s/[][\.*^$+?(){}|]/\\&/g' | awk '{ print length, $0 }' | sort -rn | cut -d' ' -f2- | paste -sd'|' -)"
    [[ -n "$nomes" ]] && echo "^(${nomes})__"
}

get_project_name() {
    local encoded="$1"
    local repo_root="$2"
    shift 2
    local scan_roots=("$@")

    local bp
    bp="$(get_memory_repo "$repo_root")/backups/projects"
    if [[ -d "$bp" ]]; then
        for d in "$bp"/*/; do
            [[ -d "$d" ]] || continue
            local src_file="${d}SOURCE.txt"
            if [[ -f "$src_file" ]]; then
                local cached="$(tr -d '\r\n' < "$src_file")"
                if [[ -n "$cached" ]]; then
                    local cached_enc="$(encode_name "$cached")"
                    if [[ "$cached_enc" == "$encoded" ]]; then
                        echo "$(basename "$d")|${cached}"
                        return 0
                    fi
                fi
            fi
        done
    fi

    for root in "${scan_roots[@]}"; do
        [[ -d "$root" ]] || continue
        local enc_root
        enc_root="$(encode_name "$root")"
        if [[ "$encoded" == "${enc_root}-"* ]]; then
            local found
            found="$(find_path_by_encoded "$root" "${encoded#"${enc_root}"-}")"
            if [[ -n "$found" ]]; then
                echo "$(basename "$found")|${found}"
                return 0
            fi
        fi
    done

    local candidate
    candidate="$(resolve_encoded_path "$encoded" 2>/dev/null)"
    if [[ -n "$candidate" ]]; then
        echo "$(basename "$candidate")|${candidate}"
        return 0
    fi

    local last_seg=""
    IFS='-' read -ra raw <<< "$encoded"
    for p in "${raw[@]}"; do
        [[ -n "$p" ]] && last_seg="$p"
    done
    [[ -z "$last_seg" ]] && last_seg="$encoded"
    echo "${last_seg}|"
    return 0
}

is_tracked_upstream() {
    local proj_root="$1"
    local rel_path="$2"
    [[ -z "$proj_root" ]] && return 1
    [[ ! -d "$proj_root/.git" ]] && return 1
    (
        cd "$proj_root"
        git ls-files --error-unmatch -- "$rel_path" >/dev/null 2>&1
    )
}

read_scan_roots() {
    local repo_root="$1"
    local cfg="${repo_root}/sources.json"

    local defaults=("$(dirname "$repo_root")")

    if [[ ! -f "$cfg" ]]; then
        printf '%s\n' "${defaults[@]}"
        return 0
    fi

    local roots
    roots="$(python3 -c "import json,sys; d=json.load(open(sys.argv[1], encoding='utf-8-sig')); sys.stdout.buffer.write('\n'.join(d.get('scan_roots', [])).encode())" "$cfg" 2>/dev/null || true)"
    if [[ -z "$roots" ]]; then
        roots="$(grep -oP '(?<="scan_roots":\s\[)[^\]]*' "$cfg" 2>/dev/null | tr ',' '\n' | sed 's/[" ]//g' | grep -v '^$' || true)"
    fi
    if [[ -z "$roots" ]]; then
        printf '%s\n' "${defaults[@]}"
    else
        printf '%s\n' "$roots"
    fi
}

find_project_dirs() {
    local root="$1"
    local max_depth="${2:-4}"
    local markers="${3:-.git package.json pyproject.toml Cargo.toml go.mod pom.xml build.gradle Pipfile composer.json mix.exs Gemfile}"
    local excludes="${4:-node_modules AppData Program Files Windows vendor dist build target __pycache__ .next .nuxt .venv venv .gradle bower_components ProgramData}"

    [[ ! -d "$root" ]] && return 0

    local find_args=()
    for e in $excludes; do
        find_args+=(-not -path "*/${e}/*" -not -path "*/${e}")
    done

    find "$root" -maxdepth "$max_depth" -type d "${find_args[@]}" 2>/dev/null | while IFS= read -r d; do
        for m in $markers; do
            if [[ -e "$d/$m" ]]; then
                echo "$d"
                break
            fi
        done
    done | sort -u
}

read_frontmatter_field() {
    local file="$1"
    local field="$2"
    [[ ! -f "$file" ]] && return 1
    awk -v field="$field" '
        NR==1 && $0!="---" { exit }
        NR>1 && $0=="---" { exit }
        NR>1 && $0 ~ "^"field":" {
            sub("^"field":[[:space:]]*", "")
            print
            exit
        }
    ' "$file"
}
