#!/usr/bin/env bash
# test-project-name.sh - acha_projeto (lib-paths.sh): qual copia e de cada ~/.claude/projects/<codigo>

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib-paths.sh"

PASSED=0
FAILED=0
check() {
    local nome="$1"
    shift
    if "$@"; then PASSED=$((PASSED + 1)); else FAILED=$((FAILED + 1)); echo "FAIL: $nome (nome=${PROJ_NOME:-} fonte=${PROJ_FONTE:-})"; fi
}

BASE="$(cd "$(mktemp -d)" && { pwd -W 2>/dev/null || pwd -P; })"
trap 'rm -rf "$BASE"' EXIT
BP="$BASE/capybara-memory/backups/projects"
RAIZ="$BASE/projetos"
caminho_daqui "$RAIZ"
AQUI="$REPLY"
export HOME="$BASE/casa"
mkdir -p "$BASE/repo" "$BP" "$HOME" "$RAIZ/gamma_proj" "$RAIZ/Meus Sites/loja.web" "$RAIZ/clienteA/frontend" "$RAIZ/clienteB/frontend" "$RAIZ/.oculta" "$RAIZ/junto" "$RAIZ/mudou/para/ca"

copia() {
    mkdir -p "$BP/$1"
    if [[ $# -gt 1 ]]; then printf "$2" > "$BP/$1/SOURCE.txt"; fi
}
copia alpha 'C:\\Users\\fulano\\projetos\\alpha\r\n'
copia beta /home/fulano/projetos/beta
copia betb /home/fulano/projetos/beta
copia com-bom '\xef\xbb\xbf/home/fulano/com-bom\n'
copia sem-source
copia admin.core '/home/outra/projetos/admin.core'
copia Lista-Compras
copia dup.x
copia dup_x
copia ca '/home/fulano/antigo/mudou/para/ca'
printf '{"scan_roots": ["%s"], "extra_projects": {"Escolhido": "%s/junto", "sumiu": "%s/nao-existe"}}\n' "$RAIZ" "$RAIZ" "$RAIZ" > "$BASE/repo/sources.json"
carrega_indice "$BASE/repo"
COD="$(encode_name "$RAIZ")"
e() { [[ "$PROJ_NOME|$PROJ_FONTE" == "$1" ]]; }

acha_projeto c--Users-fulano-projetos-alpha
if [[ -n "$NO_WINDOWS" ]]; then check "SOURCE.txt do Windows, com quebra de linha" e 'alpha|/c/Users/fulano/projetos/alpha'
else check "SOURCE.txt do Windows, com quebra de linha" e 'alpha|C:\Users\fulano\projetos\alpha'; fi
acha_projeto C--Users-fulano-projetos-alpha
check "unidade em maiuscula e a mesma pasta" test "$PROJ_NOME" = alpha
acha_projeto -home-fulano-projetos-beta
check "SOURCE.txt repetido: vence a primeira copia" e 'beta|/home/fulano/projetos/beta'
acha_projeto -home-fulano-com-bom
check "SOURCE.txt com BOM" e 'com-bom|/home/fulano/com-bom'
acha_projeto "$COD-gamma-proj"
check "acha a pasta no scan root" e "gamma_proj|$AQUI/gamma_proj"
acha_projeto "$COD-Meus-Sites-loja-web"
check "dentro de uma subpasta: leva o nome dela" e "Meus Sites-loja.web|$AQUI/Meus Sites/loja.web"
acha_projeto "$COD--oculta"
check "pasta que comeca com ponto" e ".oculta|$AQUI/.oculta"
acha_projeto "$COD-clienteA-frontend"
check "frontend de um cliente" e "clienteA-frontend|$AQUI/clienteA/frontend"
acha_projeto "$COD-clienteB-frontend"
check "frontend do outro cliente" e "clienteB-frontend|$AQUI/clienteB/frontend"
acha_projeto "$COD-mudou-para-ca"
check "mesmo final do caminho de outro PC: e a mesma copia" e "ca|$AQUI/mudou/para/ca"
acha_projeto "$COD-junto"
check "nome escolhido em extra_projects" e "Escolhido|$AQUI/junto"
acha_projeto "$COD-admin-core"
check "sem a pasta, casa com a copia de mesmo nome codificado" e 'admin.core|'
acha_projeto "$COD-lista-compras"
check "casa sem diferenciar maiusculas" e 'Lista-Compras|'
acha_projeto "$COD-novo-proj-x"
check "sem casamento, usa o nome inteiro relativo ao scan root" e 'novo-proj-x|'
acha_projeto "$COD-dup-x"
check "duas copias com o mesmo nome codificado nao decidem sozinhas" e 'dup-x|'
acha_projeto "$(encode_name "$HOME")-Downloads-boo-mas-main"
check "fora dos scan roots, usa o nome relativo a pasta pessoal" e 'Downloads-boo-mas-main|'
acha_projeto c--capybara-teste-nao-existe-zeta
check "fora de tudo, usa o nome inteiro sem a unidade" e 'capybara-teste-nao-existe-zeta|'
if [[ -n "$NO_WINDOWS" ]]; then
    acha_projeto c--
    check "raiz do disco" e 'C|/c'
    codigo_da_pasta 'C:\'
    check "codigo da raiz do disco" test "$REPLY" = c--
    caminho_pra_guardar /c/Users/ana/x
    check "SOURCE.txt no formato que o PowerShell le" test "$REPLY" = 'C:\Users\ana\x'
else
    acha_projeto -
    check "raiz do disco" e 'raiz|/'
    mkdir -p "$RAIZ/Site" "$RAIZ/site"
    acha_projeto "$COD-site"
    check "no Linux, Site e site sao pastas diferentes" e "site|$AQUI/site"
    acha_projeto "$COD-Site"
    check "e cada uma tem a sua copia" test "$PROJ_FONTE" = "$AQUI/Site" -a "${PROJ_NOME,,}" != site
fi

prefixo_da_pasta "$RAIZ/"
check "comeco do codigo do que esta na pasta" test "$REPLY" = "$(encode_name "$RAIZ")-"
prefixo_da_pasta 'D:\'
check "comeco do codigo do que esta na raiz de um disco" test "$REPLY" = d--
prefixo_da_pasta /
check "comeco do codigo do que esta na raiz do Linux" test "$REPLY" = -

nome_da_copia "$AQUI/clienteA/frontend"
check "nome_da_copia repete a resposta" test "$COPIA" = clienteA-frontend
acha_local admin.core
check "acha_local: a copia de outro PC nao aparece aqui" test $? -eq 1 -a -z "$LOCAL"
acha_local gamma_proj so_copia
check "acha_local so_copia: sem copia, nada" test $? -eq 1

echo
echo "==== test-project-name-sh ===="
echo "passed: $PASSED"
echo "failed: $FAILED"
[[ "$FAILED" -eq 0 ]]
