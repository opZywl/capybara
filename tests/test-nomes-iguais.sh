#!/usr/bin/env bash
# test-nomes-iguais.sh - projetos com o mesmo nome de pasta, projeto que mudou de lugar e add-project --nome

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"
. "$REPO_ROOT/lib-paths.sh"

for f in setup.sh add-project.sh discover.sh; do cp "$REPO_ROOT/$f" "$RAIZ/$f"; done
rm -rf "$FHOME/.claude/projects"
mkdir -p "$BASE/proj" "$BASE/outros"
PROJ="$(real "$BASE/proj")"
OUTROS="$(real "$BASE/outros")"
printf '{"scan_roots": ["%s"], "extra_projects": {}}\n' "$PROJ" > "$RAIZ/sources.json"

viva() { echo "$FHOME/.claude/projects/$(encode_name "$1")/memory"; }
poe() {
    mkdir -p "$1" "$(viva "$1")"
    printf '%s\n' "$3" > "$(viva "$1")/$2"
}
le() { cat "$(viva "$1")/$2" 2>/dev/null; }
copias() { git -C "$ORIGIN" ls-tree --name-only main backups/projects/ | sed 's#^backups/projects/##' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }
na_copia() { no_origin "backups/projects/$1"; }
diz() { grep -q -- "$1" <<< "$OUT"; }
nao_diz() { ! diz "$1"; }

for c in A B; do
    p="$PROJ/cliente$c/frontend"
    poe "$p" MEMORY.md "indice do cliente$c"
    poe "$p" "cliente$c.md" "nota do cliente$c"
    mkdir -p "$p/.claude/agents"
    printf 'agente do cliente%s\n' "$c" > "$p/.claude/agents/a.md"
done
roda
check "dois projetos com o mesmo nome de pasta: uma copia para cada um ($(copias))" test "$EC $(copias)" = "0 clienteA-frontend clienteB-frontend"
check "cada copia so tem o que e do projeto dela" test "$(na_copia clienteA-frontend/memory/MEMORY.md) | $(na_copia clienteB-frontend/memory/MEMORY.md) | $(na_copia clienteA-frontend/memory/clienteB.md)$(na_copia clienteB-frontend/agents/a.md)" = "indice do clienteA | indice do clienteB | agente do clienteB"
roda
check "nada mudou: nada para enviar" diz "Nada novo"

poe "$PROJ/frontend" MEMORY.md "indice da solta"
roda
check "o que fica direto na pasta de projetos usa o proprio nome ($(copias))" test "$(na_copia frontend/memory/MEMORY.md)" = "indice da solta"

cria_pc2 "$BASE/pc2/dev"
DEV="$(real "$BASE/pc2/dev")"
mkdir -p "$DEV/clienteA/frontend" "$DEV/clienteB/frontend"
mv "$BASE/proj" "$BASE/proj-do-pc1"
roda_script setup.sh
check "outro PC, em outra pasta: cada projeto recebe a memoria certa (ec $EC)" test "$EC | $(le "$DEV/clienteA/frontend" MEMORY.md) | $(le "$DEV/clienteB/frontend" MEMORY.md) | $(le "$DEV/clienteA/frontend" clienteB.md)" = "0 | indice do clienteA | indice do clienteB | "
check "outro PC: os agentes tambem" test "$(cat "$DEV/clienteB/frontend/.claude/agents/a.md")" = "agente do clienteB"
poe "$DEV/clienteC/frontend" MEMORY.md "indice do clienteC"
poe "$DEV/clienteB/frontend" clienteB.md "nota do clienteB, mudada no PC 2"
roda
check "outro PC envia: usa as mesmas copias e nao toma a de um projeto que so existe no primeiro ($(copias))" test "$(copias) | $(na_copia frontend/memory/MEMORY.md) | $(na_copia clienteB-frontend/memory/clienteB.md)" = "clienteA-frontend clienteB-frontend clienteC-frontend frontend | indice da solta | nota do clienteB, mudada no PC 2"
check "avisa como juntar, se for o mesmo projeto" diz "A copia frontend e de uma pasta que nao esta neste PC.*--nome frontend"
roda --check-only
check "outro PC: depois de enviar fica em dia (ec $EC)" test "$EC" -eq 0

mv "$BASE/proj-do-pc1" "$BASE/proj"
mv "$BASE/pc2/dev" "$BASE/pc2/dev-do-pc2"
usa_pc 1
roda
roda --check-only
check "de volta ao primeiro PC: a pasta do outro nao vira mudanca (ec $EC)" test "$EC $(git -C "$ORIGIN" rev-list --count main -- backups/projects/clienteA-frontend/SOURCE.txt)" = "0 1"

velha="$PROJ/loja"
nova="$OUTROS/loja"
poe "$velha" nota.md "nota da loja"
roda
mv "$velha" "$nova"
poe "$nova" nova.md "escrita depois da mudanca"
roda
caminho_daqui "$nova"
caminho_pra_guardar "$REPLY"
check "pasta mudou de lugar: continua na mesma copia ($(copias): $(na_copia loja/SOURCE.txt))" test "$(na_copia loja/SOURCE.txt) $(na_copia loja/memory/nova.md)" = "$REPLY escrita depois da mudanca"
roda
check "pasta mudou de lugar: o envio seguinte nao repete nada" diz "Nada novo"
roda --check-only
check "pasta mudou de lugar: --check-only fica em dia (ec $EC)" test "$EC" -eq 0
roda_script setup.sh
check "pasta mudou de lugar: setup traz a memoria antiga para o lugar novo (ec $EC)" test "$(le "$nova" nota.md)" = "nota da loja"
poe "$nova" nota.md "nota da loja, versao 2"
roda
roda
check "a pasta antiga, com a versao velha, nao vira aviso para sempre" test "$(na_copia loja/memory/nota.md) $(grep -c 'mudaram em outro PC' <<< "$OUT")" = "nota da loja, versao 2 0"

funda="$PROJ/clientes/loja"
mkdir -p "$PROJ/clientes"
mv "$nova" "$funda"
poe "$funda" funda.md "escrita na subpasta"
roda
check "foi para uma subpasta: copia nova, e avisa como juntar ($(copias))" test -n "$(na_copia clientes-loja/memory/funda.md)" -a -z "$(na_copia loja/memory/funda.md)" -a -n "$(grep -- '--nome loja' <<< "$OUT")"
roda_script add-project.sh "$funda" --nome loja
check "add-project --nome junta com a copia antiga (ec $EC)" test "$EC $(na_copia loja/memory/funda.md)" = "0 escrita na subpasta"
roda_script setup.sh
check "e a memoria de antes chega na subpasta" test "$(le "$funda" nota.md)" = "nota da loja, versao 2"
roda
check "depois de juntar, sem vai e volta" diz "Nada novo"
check "depois de juntar, sem aviso de outro PC" nao_diz "mudaram em outro PC"

antes="$(cat "$RAIZ/sources.json")"
roda_script add-project.sh "$PROJ/clienteB/frontend" --nome clienteA-frontend --no-sync
check "add-project --nome com o nome de outro projeto daqui: recusa (ec $EC)" test "$EC" -eq 1 -a "$(cat "$RAIZ/sources.json")" = "$antes" -a -n "$(grep 'ja e o nome de' <<< "$OUT")"
roda_script add-project.sh "$PROJ/clienteB/frontend" --no-sync
check "add-project sem --nome: guarda com o nome da copia dele (ec $EC)" test "$EC $(grep -c '"clienteB-frontend"' "$RAIZ/sources.json")" = "0 1"
roda_script add-project.sh "$PROJ/clienteB/frontend" --nome
check "add-project --nome sem o nome: mostra o uso (ec $EC)" test "$EC $(grep -c '^Uso:' <<< "$OUT")" = "1 1"
printf '{ quebrado' > "$BASE/guarda.json"
cp "$RAIZ/sources.json" "$BASE/bom.json"
cp "$BASE/guarda.json" "$RAIZ/sources.json"
roda_script add-project.sh "$PROJ/clienteB/frontend" --root --no-sync
check "sources.json ruim: add-project nao recria o arquivo (ec $EC)" test "$EC $(cat "$RAIZ/sources.json")" = "1 { quebrado"
cp "$BASE/bom.json" "$RAIZ/sources.json"
roda_script add-project.sh "$PROJ" --root --no-sync
check "add-project --root repetido: nao duplica (ec $EC)" test "$EC $(grep -c 'Ja existia em scan_roots' <<< "$OUT")" = "0 1"

if [[ -n "$NO_WINDOWS" ]]; then disco=c--; nome_disco=C; sumiu=c--capybara-antigo-que-sumiu; else disco=-; nome_disco=raiz; sumiu=-capybara-antigo-que-sumiu; fi
mkdir -p "$FHOME/.claude/projects/$disco/memory" "$FHOME/.claude/projects/$sumiu/memory"
printf 'nota da raiz\n' > "$FHOME/.claude/projects/$disco/memory/nota.md"
printf '# Memoria consolidada - espelho\n' > "$FHOME/.claude/projects/$sumiu/memory/MEMORY.md"
printf 'copia da nota\n' > "$FHOME/.claude/projects/$sumiu/memory/loja__nota.md"
printf 'nota propria\n' > "$FHOME/.claude/projects/$sumiu/memory/propria.md"
roda
check "Claude aberto na raiz do disco: envia sem quebrar (ec $EC)" test "$EC $(na_copia "$nome_disco/memory/nota.md")" = "0 nota da raiz"
check "pasta de um capybara que sumiu: so vai o que e dele ($(copias))" test "$(na_copia capybara-antigo-que-sumiu/memory/propria.md)|$(na_copia capybara-antigo-que-sumiu/memory/loja__nota.md)$(na_copia capybara-antigo-que-sumiu/memory/MEMORY.md)" = "nota propria|"
roda --check-only
check "raiz do disco: depois de enviar fica em dia (ec $EC)" test "$EC" -eq 0

roda_script discover.sh
check "discover usa os mesmos nomes (ec $EC)" test "$EC $(grep -cE '^\[BK\] (clienteA-frontend|clienteB-frontend|frontend|loja) ' <<< "$OUT")" = "0 4"

fim_da_suite test-nomes-iguais-sh
