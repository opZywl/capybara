#!/usr/bin/env bash
# test-dois-pcs-conteudo.sh - o mesmo arquivo em dois PCs: a versao velha de um nao passa por cima da nova do outro

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"
. "$REPO_ROOT/lib-paths.sh"

for f in setup.sh update.sh status.sh; do cp "$REPO_ROOT/$f" "$RAIZ/$f"; done
rm -rf "$FHOME/.claude/projects"
mkdir -p "$BASE/proj/loja"
printf '{"scan_roots": ["%s"], "extra_projects": {}}\n' "$(real "$BASE/proj")" > "$RAIZ/sources.json"
printf 'logs/\nsources.json\n' > "$RAIZ/.gitignore"
CODIGO="${BASE}/codigo.git"
git -c init.defaultBranch=main init -q --bare "$CODIGO"
git -c init.defaultBranch=main init -q "$RAIZ"
git -C "$RAIZ" add -- . 2>/dev/null
git -C "$RAIZ" commit -q -m codigo
git -C "$RAIZ" remote add origin "$CODIGO"
git -C "$RAIZ" push -q -u origin main 2>/dev/null

poe() { mkdir -p "$(dirname "$FHOME/.claude/$1")"; printf '%s\n' "$2" > "$FHOME/.claude/$1"; }
le() { cat "$FHOME/.claude/$1" 2>/dev/null; }
global() { no_origin "backups/global/$1"; }
guardados() { find "$FHOME/.claude/capybara-antes" -type f 2>/dev/null | wc -l | tr -d ' '; }

SKILL=skills/x/SKILL.md
MINHA=skills/so-minha/SKILL.md
NOTA="projects/$(encode_name "$(real "$BASE/proj/loja")")/memory/nota.md"

poe CLAUDE.md 'regras 1'
poe "$SKILL" 'skill 1'
poe "$MINHA" 'minha 1'
poe "$NOTA" 'nota 1'
roda

usa_pc 2
mkdir -p "$BASE/pc2" "$FHOME/.claude"
git clone -q -b main "$CODIGO" "$RAIZ" 2>/dev/null
cp "$BASE/capybara/sources.json" "$RAIZ/"
git clone -q "$ORIGIN" "$MEM" 2>/dev/null
mkdir -p "$LOGS"
roda_script setup.sh
check "PC 2 recebe o que o PC 1 guardou (ec $EC)" test "$EC $(le CLAUDE.md) $(le "$SKILL") $(le "$NOTA")" = "0 regras 1 skill 1 nota 1"

usa_pc 1
poe CLAUDE.md 'regras 2'
poe "$SKILL" 'skill 2'
poe "$NOTA" 'nota 2'
roda
usa_pc 2
roda
check "PC 2 nao mexeu em nada: o envio dele nao desfaz o do PC 1 (ec $EC)" test "$EC $(global CLAUDE.md) $(global "$SKILL")" = "0 regras 2 skill 2"
check "a memoria do projeto tambem nao volta para a versao velha" test "$(no_origin backups/projects/loja/memory/nota.md)" = "nota 2"
check "PC 2 fica sabendo que tem versao nova, e como trazer" grep -q '3 arquivo(s) mudaram em outro PC.*update\.sh' <<< "$OUT"
roda --check-only
check "isso nao conta como coisa por enviar (ec $EC)" test "$EC" -eq 0
roda_script status.sh
check "status mostra o que falta e o que chegou (ec $EC)" test "$EC $(grep -c '3 arquivo(s) mudaram em outro PC' <<< "$OUT") $(grep -c 'OK - tudo sincronizado' <<< "$OUT")" = "0 1 1"

poe "$MINHA" 'minha 2, do PC 2'
roda_script update.sh
check "update no PC 2: traz o que mudou no PC 1 (ec $EC)" test "$EC $(le CLAUDE.md) $(le "$SKILL") $(le "$NOTA")" = "0 regras 2 skill 2 nota 2"
check "update no PC 2: envia antes o que mudou nele" test "$(le "$MINHA") | $(global "$MINHA")" = "minha 2, do PC 2 | minha 2, do PC 2"
check "update: nada sobra em capybara-antes, porque nada se perdeu" test "$(guardados)" -eq 0

poe CLAUDE.md 'regras 3, ainda nao enviadas'
roda_script setup.sh
check "setup sem enviar antes: nao desfaz o que so mudou aqui, e avisa (ec $EC)" test "$(le CLAUDE.md) $(grep -c 'Ficaram como estao' <<< "$OUT")" = "regras 3, ainda nao enviadas 1"
roda
check "e o envio seguinte leva" test "$(global CLAUDE.md)" = "regras 3, ainda nao enviadas"

usa_pc 1
poe CLAUDE.md 'regras 4 do PC 1'
roda
check "mudou nos dois: vale o ultimo que enviou" test "$(global CLAUDE.md)" = "regras 4 do PC 1"
check "mudou nos dois: a outra versao continua no historico" test -n "$(git -C "$ORIGIN" log -p --all | grep 'regras 3, ainda nao enviadas')"

roda_script setup.sh
rm -rf "$FHOME/.claude/skills/so-minha"
roda
usa_pc 2
roda
check "apagado de proposito no PC 1: o PC 2 nao manda de volta, e a dele continua" test -z "$(global "$MINHA")" -a -n "$(le "$MINHA")"

poe "$SKILL" 'skill 3 do PC 2'
roda
usa_pc 1
rm -rf "$FHOME/.claude/skills/x"
roda
check "apagado no PC 1, mas mudado depois no PC 2: continua na copia" test "$(global "$SKILL")" = "skill 3 do PC 2"

roda_script setup.sh
usa_pc 2
rm -f "$FHOME/.claude/capybara-enviados.txt"
usa_pc 1
poe "$SKILL" 'skill 4 do PC 1'
roda
usa_pc 2
roda
check "vindo de uma versao sem a lista: a velha que a copia ja teve nao passa por cima" test "$(global "$SKILL")" = "skill 4 do PC 1"

usa_pc 1
rm -rf "$FHOME/.claude"
mkdir -p "$FHOME/.claude"
roda
check "pasta .claude apagada: a copia continua inteira (ec $EC)" test -n "$(global CLAUDE.md)" -a -n "$(global "$SKILL")"

fim_da_suite test-dois-pcs-conteudo-sh
