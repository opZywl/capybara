#!/usr/bin/env bash
# lib-paths.sh - Helpers compartilhados (source este arquivo).
# Quem devolve texto sem abrir outro processo deixa a resposta em REPLY.

if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 404)); then
    echo "ERRO: estes scripts precisam do bash 4.4 ou mais novo, e este e o ${BASH_VERSION}. No macOS: brew install bash, e abra outro terminal." >&2
    exit 1
fi

NO_WINDOWS=""
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then NO_WINDOWS=1; fi

# Um acento conta como uma letra so
if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" != *[Uu][Tt][Ff]* ]]; then
    unset LC_ALL
    export LC_CTYPE=C.UTF-8
fi

codifica() {
    local fora='[^ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789]'
    REPLY="${1//$fora/-}"
}

codifica_caminho() {
    local unidade
    if [[ "$1" =~ ^([A-Za-z]):(.*)$ || ( -n "$NO_WINDOWS" && "$1" =~ ^/([A-Za-z])(/.*)?$ ) ]]; then
        unidade="${BASH_REMATCH[1],,}"
        codifica "${BASH_REMATCH[2]:-/}"
        REPLY="${unidade}-${REPLY}"
    else
        codifica "$1"
    fi
}

codifica_nome() { codifica "$1"; printf '%s' "$REPLY"; }
encode_name() { codifica_caminho "$1"; printf '%s\n' "$REPLY"; }

codigo_comparavel() {
    REPLY="$1"
    if [[ "$1" =~ ^[A-Za-z]-- ]]; then REPLY="${1,,}"; fi
}

codigo_da_pasta() {
    local pasta="${1%/}"
    pasta="${pasta%\\}"
    codifica_caminho "${pasta:-/}"
    codigo_comparavel "$REPLY"
}

# Como comeca o codigo do que esta dentro da pasta. A raiz do disco ja termina no separador
prefixo_da_pasta() {
    local pasta="${1%/}"
    pasta="${pasta%\\}"
    codigo_da_pasta "$1"
    if [[ -z "$pasta" || "$pasta" =~ ^[A-Za-z]:$ || ( -n "$NO_WINDOWS" && "$pasta" =~ ^/[A-Za-z]$ ) ]]; then return 0; fi
    REPLY+="-"
}

# Caminho do Windows no formato do Git Bash, e o contrario na hora de guardar no SOURCE.txt
caminho_daqui() {
    REPLY="$1"
    if [[ -n "$NO_WINDOWS" && "$1" =~ ^([A-Za-z]):(.*)$ ]]; then REPLY="/${BASH_REMATCH[1],,}${BASH_REMATCH[2]//\\//}"; fi
    if [[ "$REPLY" == ?*/ ]]; then REPLY="${REPLY%/}"; fi
}

caminho_pra_guardar() {
    REPLY="$1"
    if [[ -n "$NO_WINDOWS" && "$1" =~ ^/([A-Za-z])(/.*)?$ ]]; then
        REPLY="${BASH_REMATCH[2]:-/}"
        REPLY="${BASH_REMATCH[1]^}:${REPLY//\//\\}"
    fi
}

# Anda pelas pastas ate achar a que tem este codigo. Em cada nivel tenta o nome mais longo primeiro
# (espaco, acento, _ . e - viram - no codigo). Deixa o caminho em ACHADO.
acha_pelo_codigo() {
    local dir="${1%/}" resto="$2" filho quase="" i maior melhor
    local -a cand=()
    if [[ -z "$resto" ]]; then
        ACHADO="${dir:-/}"
        return 0
    fi
    for filho in "$dir"/*/ "$dir"/.[!.]*/; do
        filho="${filho%/}"
        codifica "${filho##*/}"
        if [[ "${resto,,}" != "${REPLY,,}" && "${resto,,}" != "${REPLY,,}-"* ]]; then continue; fi
        if [[ -L "$filho" || ! -d "$filho" ]]; then continue; fi
        if [[ "$REPLY" == "$resto" ]]; then
            ACHADO="$filho"
            return 0
        fi
        if [[ ${#REPLY} -eq ${#resto} ]]; then quase="$filho"; else cand+=("${#REPLY}|${filho}"); fi
    done
    if [[ -n "$quase" ]]; then
        ACHADO="$quase"
        return 0
    fi
    while [[ ${#cand[@]} -gt 0 ]]; do
        maior=-1
        for i in "${!cand[@]}"; do
            if [[ "${cand[$i]%%|*}" -gt "$maior" ]]; then
                maior="${cand[$i]%%|*}"
                melhor="$i"
            fi
        done
        filho="${cand[$melhor]#*|}"
        unset "cand[$melhor]"
        if acha_pelo_codigo "$filho" "${resto:$((maior + 1))}"; then return 0; fi
    done
    return 1
}

acha_pasta() {
    local unidade
    if [[ "$1" == -* && -z "$NO_WINDOWS" ]]; then
        acha_pelo_codigo "" "${1#-}"
        return
    fi
    [[ -n "$NO_WINDOWS" && "$1" =~ ^([A-Za-z])--(.*)$ ]] || return 1
    unidade="${BASH_REMATCH[1],,}"
    [[ -d "/${unidade}" ]] || return 1
    acha_pelo_codigo "/${unidade}" "${BASH_REMATCH[2]}"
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
    acha_python || return 1
    "$PYTHON_DAQUI" -c 'import json, sys
try:
    json.load(open(sys.argv[1], encoding="utf-8-sig"))
except ValueError:
    sys.exit(3)' "$1/sources.json" 2>/dev/null
    [[ $? -eq 3 ]]
}

grava_hook_envio() {
    pede_python || return 1
    "$PYTHON_DAQUI" - "${HOME}/.claude/settings.json" "${1:-}" <<'PY'
import json, re, sys

caminho, comando = sys.argv[1], sys.argv[2]
try:
    with open(caminho, encoding='utf-8-sig') as f:
        texto = f.read()
    d = json.loads(texto) if texto.strip() else {}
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

INDICE_GERADO='^[^A-Za-z#]*# Memoria consolidada'
declare -A ENVIADO=()

id_copia() {
    local git="$1/.git"
    [[ -d "$git" ]] || git="$(git -C "$1" rev-parse --absolute-git-dir)"
    if [[ "${2:-}" == cria && ! -f "$git/capybara-id" ]]; then printf '%s' "$(date +%s)$RANDOM$RANDOM$$" > "$git/capybara-id"; fi
    [[ -f "$git/capybara-id" ]] && tr -d '\r\n' < "$git/capybara-id"
}

le_enviados() {
    local arquivo="${HOME}/.claude/capybara-enviados.txt" id linha
    ENVIADO=()
    [[ -f "$arquivo" ]] || return 0
    id="$(id_copia "$1")" || return 0
    read -r linha < "$arquivo"
    [[ -n "$id" && "$linha" == "# $id" ]] || return 0
    while IFS= read -r linha; do
        if [[ "${linha:64:2}" == "  " ]]; then ENVIADO["${linha:66}"]="${linha:0:64}"; fi
    done < <(cut -f1 "$arquivo")
    return 0
}

guarda_enviados() {
    local arquivo="${HOME}/.claude/capybara-enviados.txt"
    [[ -d "${HOME}/.claude" ]] || return 0
    { echo "# $(id_copia "$1" cria)"; LC_ALL=C sort -u -k2 "$2"; } > "${arquivo}.novo" && mv -f "${arquivo}.novo" "$arquivo"
}

if command -v sha256sum >/dev/null 2>&1; then SOMA=(sha256sum); else SOMA=(shasum -a 256); fi

marca_de() {
    local linha
    linha="$("${SOMA[@]}" < "$1")"
    printf '%s' "${linha:0:64}"
}

le_marcas() {
    local -n mapa="$1"
    local pasta="$2" linha
    mapa=()
    [[ -d "$pasta" ]] || return 0
    while IFS= read -r linha; do
        if [[ "$linha" == \\* ]]; then printf -v linha '%b' "${linha:1}"; fi
        if [[ "${linha:66}" == "$pasta"/* ]]; then mapa["${linha:$((${#pasta} + 67))}"]="${linha:0:64}"; fi
    done < <(find -H "$pasta" \( -name .git -o -name .staging -o -name .trash -o -name synced \) -prune -o -type f -print0 2>/dev/null | xargs -0 "${SOMA[@]}")
    return 0
}

# Chave da lista de enviados: <codigo da pasta>|<caminho na copia>, ou so o caminho na copia para os globais
copia_da_chave() {
    REPLY="$1"
    if [[ "$1" =~ ^[A-Za-z0-9-]+\|(.*)$ ]]; then REPLY="${BASH_REMATCH[1]}"; fi
}

sem_mudanca_aqui() {
    local mem="$1" chave="$2" arquivo="$3" marca="$4" objeto
    if [[ -n "${ENVIADO["$chave"]:-}" ]]; then
        [[ "${ENVIADO["$chave"]}" == "$marca" ]]
        return
    fi
    copia_da_chave "$chave"
    objeto="$(git -C "$mem" hash-object --path="$REPLY" -- "$arquivo" 2>/dev/null)" \
        && [[ -n "$(git --literal-pathspecs -C "$mem" log -1 --format=%h --find-object="$objeto" origin/main -- "$REPLY" 2>/dev/null)" ]]
}

indice_gerado() {
    local linha=""
    [[ -f "$1" ]] || return 1
    IFS= read -r linha < "$1" || true
    [[ "$linha" =~ $INDICE_GERADO ]]
}

padrao_consolidada() {
    local nomes
    nomes="$(find "$1" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sed -E 's#.*/##; s/[][\.*^$+?(){}|]/\\&/g' | awk '{ print length, $0 }' | sort -rn | cut -d' ' -f2- | paste -sd'|' -)"
    [[ -n "$nomes" ]] && echo "^(${nomes})__"
}

acha_python() {
    local p
    [[ -n "${PYTHON_DAQUI:-}" ]] && return 0
    for p in python3 python; do
        if "$p" -c 'import sys; sys.exit(sys.version_info[0] != 3)' >/dev/null 2>&1; then
            PYTHON_DAQUI="$p"
            return 0
        fi
    done
    return 1
}

pede_python() {
    acha_python && return 0
    echo "ERRO: falta o Python 3 (python3 no PATH)." >&2
    return 1
}

sources_em_linhas() {
    local junto
    acha_python && "$PYTHON_DAQUI" - "$1" <<'PY' 2>/dev/null && return 0
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8-sig'))
raizes = d.get('scan_roots') or []
linhas = ['R\t.\t%s' % r for r in ([raizes] if isinstance(raizes, str) else raizes)]
linhas += ['E\t%s\t%s' % par for par in (d.get('extra_projects') or {}).items()]
sys.stdout.buffer.write(''.join(l + '\n' for l in linhas).encode())
PY
    junto="$(tr -d '\r\n' < "$1")"
    sed -nE 's/.*"scan_roots"[[:space:]]*:[[:space:]]*\[([^]]*)\].*/\1/p' <<< "$junto" | grep -oE '"[^"]+"' | sed -E 's/^"(.*)"$/R\t.\t\1/; s/\\\\/\\/g'
    sed -nE 's/.*"extra_projects"[[:space:]]*:[[:space:]]*\{([^}]*)\}.*/\1/p' <<< "$junto" | grep -oE '"[^"]+"[[:space:]]*:[[:space:]]*"[^"]+"' | sed -E 's/^"([^"]+)"[[:space:]]*:[[:space:]]*"([^"]+)"$/E\t\1\t\2/; s/\\\\/\\/g'
    return 0
}

declare -A COPIAS=() COPIA_DO_CODIGO=() COPIA_DO_NOME=() FONTE_DA_COPIA=() EXTRA=() EXTRA_NOME=() EXTRA_DO_CODIGO=() DONO=()
SCAN_ROOTS=()

# Le sources.json e as copias uma vez so. Chame no shell principal, nunca dentro de $( ).
# Nome de copia nao diferencia maiusculas, porque a mesma copia tambem abre no Windows e no macOS.
carrega_indice() {
    local repo="$1" tipo nome caminho d chave
    [[ "${INDICE_DE:-}" == "$repo" ]] && return 0
    INDICE_DE="$repo"
    if [[ -f "$repo/sources.json" ]]; then
        while IFS=$'\t' read -r tipo nome caminho; do
            [[ -n "$caminho" ]] || continue
            caminho_daqui "$caminho"
            if [[ "$tipo" == R ]]; then
                SCAN_ROOTS+=("$REPLY")
            elif [[ -d "$REPLY" ]]; then
                EXTRA["${nome,,}"]="$REPLY"
                EXTRA_NOME["${nome,,}"]="$nome"
                codigo_da_pasta "$REPLY"
                EXTRA_DO_CODIGO["$REPLY"]="${nome,,}"
            fi
        done < <(sources_em_linhas "$repo/sources.json")
    fi
    [[ ${#SCAN_ROOTS[@]} -gt 0 ]] || SCAN_ROOTS=("$(dirname "$repo")")
    for d in "$(get_memory_repo "$repo")/backups/projects"/*/; do
        d="${d%/}"
        [[ -d "$d" ]] || continue
        nome="${d##*/}"
        chave="${nome,,}"
        COPIAS["$chave"]="$nome"
        codifica "$nome"
        if [[ -n "${COPIA_DO_NOME["${REPLY,,}"]:-}" ]]; then COPIA_DO_NOME["${REPLY,,}"]="|"; else COPIA_DO_NOME["${REPLY,,}"]="$nome"; fi
        [[ -f "$d/SOURCE.txt" ]] || continue
        caminho=""
        IFS= read -r caminho < "$d/SOURCE.txt" || true
        caminho="${caminho#$'\xef\xbb\xbf'}"
        if [[ "$caminho" =~ ^[[:space:]]*(.*[^[:space:]])[[:space:]]*$ ]]; then
            caminho_daqui "${BASH_REMATCH[1]}"
            FONTE_DA_COPIA["$chave"]="$REPLY"
            codigo_da_pasta "$REPLY"
            [[ -n "${COPIA_DO_CODIGO["$REPLY"]:-}" ]] || COPIA_DO_CODIGO["$REPLY"]="$nome"
        fi
    done
    return 0
}

junta() {
    local IFS="$1"
    shift
    REPLY="$*"
}

partes_do_caminho() {
    local caminho="${1//\\//}" raiz=raiz parte
    local -
    set -f
    if [[ "$caminho" =~ ^([A-Za-z]):(.*)$ || ( -n "$NO_WINDOWS" && "$caminho" =~ ^/([A-Za-z])(/.*)?$ ) ]]; then
        raiz="${BASH_REMATCH[1]^}"
        caminho="${BASH_REMATCH[2]:-}"
    fi
    PARTES=()
    local IFS=/
    for parte in $caminho; do
        if [[ -n "$parte" ]]; then PARTES+=("$parte"); fi
    done
    [[ ${#PARTES[@]} -gt 0 ]] || PARTES=("$raiz")
}

# Pasta deste PC para uma copia, em LOCAL: a de extra_projects, a do SOURCE.txt, o fim daquele caminho
# dentro de um scan root, ou <scan root>/<nome>. so_copia: so se a copia existe. sem_extra: ignora extra_projects.
acha_local() {
    local nome="$1" modo="${2:-}" chave="${1,,}" guardado fim raiz i
    local -a fins=()
    LOCAL="${EXTRA["$chave"]:-}"
    if [[ -n "$LOCAL" && "$modo" != sem_extra ]]; then return 0; fi
    LOCAL=""
    if [[ "$modo" == so_copia && -z "${COPIAS["$chave"]:-}" ]]; then return 1; fi
    guardado="${FONTE_DA_COPIA["$chave"]:-}"
    if [[ -n "$guardado" ]]; then
        if [[ -d "$guardado" ]]; then
            LOCAL="$guardado"
            return 0
        fi
        partes_do_caminho "$guardado"
        for ((i = 0; i < ${#PARTES[@]}; i++)); do
            junta / "${PARTES[@]:i}"
            [[ ${#REPLY} -ge ${#nome} ]] || break
            fins+=("$REPLY")
        done
    fi
    for fim in "${fins[@]}" "$nome"; do
        for raiz in "${SCAN_ROOTS[@]}"; do
            if [[ -d "${raiz%/}/${fim}" ]]; then
                LOCAL="${raiz%/}/${fim}"
                return 0
            fi
        done
    done
    return 1
}

nivel_no_scan_root() {
    local caminho="$1" raiz base maior=0 nivel=1
    [[ -z "$NO_WINDOWS" ]] || caminho="${caminho,,}"
    for raiz in "${SCAN_ROOTS[@]}"; do
        base="${raiz%/}/"
        [[ -z "$NO_WINDOWS" ]] || base="${base,,}"
        if [[ "$caminho" == "$base"?* && ${#base} -gt "$maior" ]]; then
            maior=${#base}
            partes_do_caminho "${caminho:$maior}"
            nivel=${#PARTES[@]}
        fi
    done
    REPLY="$nivel"
}

# Nome da copia de uma pasta deste PC, em COPIA: a copia que ja e dela, ou o menor nome livre
# (frontend; se for de outro projeto, clienteA-frontend). Dentro de subpastas, ja nasce com o nome delas.
nome_da_copia() {
    local caminho="$1" codigo nivel nome="" livre="" dono chave n
    local -a partes=()
    codigo_da_pasta "$caminho"
    codigo="$REPLY"
    nivel_no_scan_root "$caminho"
    nivel="$REPLY"
    partes_do_caminho "$caminho"
    partes=("${PARTES[@]}")
    for ((n = 1; n <= ${#partes[@]}; n++)); do
        junta - "${partes[@]: -n}"
        nome="$REPLY"
        chave="${nome,,}"
        dono="${DONO["$chave"]:-}"
        if [[ -z "$dono" ]] && acha_local "$nome" so_copia; then
            codigo_da_pasta "$LOCAL"
            dono="$REPLY"
        fi
        if [[ "$dono" == "$codigo" ]]; then
            COPIA="${COPIAS["$chave"]:-$nome}"
            return 0
        fi
        if [[ -z "$dono" && -z "$livre" && "$n" -ge "$nivel" ]]; then livre="$nome"; fi
    done
    [[ -n "$livre" ]] || livre="$nome"
    DONO["${livre,,}"]="$codigo"
    COPIA="${COPIAS["${livre,,}"]:-$livre}"
}

sufixo_codificado() {
    local encoded="$1" codigo base maior=0
    codigo_comparavel "$encoded"
    codigo="$REPLY"
    for base in "${SCAN_ROOTS[@]}" "$HOME"; do
        prefixo_da_pasta "$base"
        if [[ "$codigo" == "$REPLY"?* && ${#REPLY} -gt "$maior" ]]; then maior=${#REPLY}; fi
    done
    REPLY="${encoded:$maior}"
    if [[ "$maior" -eq 0 ]]; then
        REPLY="${REPLY#[A-Za-z]--}"
        REPLY="${REPLY#-}"
    fi
    [[ -n "$REPLY" ]] || REPLY="$encoded"
}

# Nome da copia e pasta de um ~/.claude/projects/<codigo>, em PROJ_NOME e PROJ_FONTE (vazia se nao achou a pasta)
acha_projeto() {
    local encoded="$1" codigo chave raiz
    codigo_comparavel "$encoded"
    codigo="$REPLY"
    PROJ_NOME=""
    PROJ_FONTE=""
    chave="${EXTRA_DO_CODIGO["$codigo"]:-}"
    if [[ -n "$chave" ]]; then
        PROJ_NOME="${COPIAS["$chave"]:-${EXTRA_NOME["$chave"]}}"
        PROJ_FONTE="${EXTRA["$chave"]}"
        return 0
    fi
    PROJ_NOME="${COPIA_DO_CODIGO["$codigo"]:-}"
    if [[ -n "$PROJ_NOME" && -z "${EXTRA["${PROJ_NOME,,}"]:-}" ]]; then
        PROJ_FONTE="${FONTE_DA_COPIA["${PROJ_NOME,,}"]}"
        return 0
    fi
    for raiz in "${SCAN_ROOTS[@]}"; do
        [[ -d "$raiz" ]] || continue
        prefixo_da_pasta "$raiz"
        [[ "$codigo" == "$REPLY"?* ]] || continue
        if acha_pelo_codigo "$raiz" "${encoded:${#REPLY}}"; then
            PROJ_FONTE="$ACHADO"
            break
        fi
    done
    if [[ -z "$PROJ_FONTE" ]] && acha_pasta "$encoded"; then PROJ_FONTE="$ACHADO"; fi
    if [[ -n "$PROJ_FONTE" ]]; then
        nome_da_copia "$PROJ_FONTE"
        PROJ_NOME="$COPIA"
        return 0
    fi
    sufixo_codificado "$encoded"
    PROJ_NOME="${COPIA_DO_NOME["${REPLY,,}"]:-|}"
    if [[ "$PROJ_NOME" == "|" ]]; then PROJ_NOME="$REPLY"; fi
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

find_project_dirs() {
    local root="$1" max_depth="${2:-4}" d m ultimo=""
    local -a poda=()
    [[ -d "$root" ]] || return 0
    for d in node_modules AppData 'Program Files' 'Program Files (x86)' ProgramData Windows vendor dist build target __pycache__ .next .nuxt .venv venv .gradle bower_components; do
        poda+=(-name "$d" -o)
    done
    while IFS= read -r d; do
        if [[ -n "$ultimo" && "$d" == "$ultimo"* ]]; then continue; fi
        for m in .git package.json pyproject.toml Cargo.toml go.mod pom.xml build.gradle Pipfile composer.json mix.exs Gemfile; do
            if [[ -e "$d$m" ]]; then
                printf '%s\n' "${d%/}"
                ultimo="$d"
                break
            fi
        done
    done < <(find "$root" -maxdepth "$max_depth" -type d \( "${poda[@]}" -name '$*' \) -prune -o -type d -print 2>/dev/null | sed 's#/*$#/#' | LC_ALL=C sort)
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
