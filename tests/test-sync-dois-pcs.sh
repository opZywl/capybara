#!/usr/bin/env bash
# test-sync-dois-pcs.sh - PC formatado, dois PCs, envio interrompido e memoria de projeto: so some da copia o que foi apagado de proposito

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"

for f in memoria.sh install-hook.sh uninstall-hook.sh setup.sh; do cp "$REPO_ROOT/$f" "$RAIZ/$f"; done
git -c init.defaultBranch=main init -q "$RAIZ"
rm -rf "$FHOME/.claude/projects"

poe() { mkdir -p "$(dirname "$FHOME/.claude/$1")"; printf '%s\n' "$2" > "$FHOME/.claude/$1"; }
copia() { git -C "$ORIGIN" ls-tree -r --name-only main -- backups/global | sed 's#^backups/global/##' | grep -vx settings.json | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }
formata() {
    rm -rf "$MEM" "$FHOME/.claude"
    mkdir -p "$FHOME/.claude"
    git clone -q "$ORIGIN" "$MEM" 2>/dev/null
}

poe CLAUDE.md 'minhas regras'
poe skills/x/SKILL.md x
poe skills/y/SKILL.md y
poe agents/a.md a
roda
TUDO="CLAUDE.md agents/a.md skills/x/SKILL.md skills/y/SKILL.md"
check "primeiro envio leva tudo ($(copia))" test "$EC $(copia)" = "0 $TUDO"

formata
roda
check "PC formatado com o mesmo nome, sync direto: nao apaga nada ($(copia))" test "$EC $(copia)" = "0 $TUDO"
formata
roda_script memoria.sh ligar
check "PC formatado com o mesmo nome, ligar: traz tudo de volta (ec $EC)" test "$EC" -eq 0 -a -f "$FHOME/.claude/CLAUDE.md" -a -f "$FHOME/.claude/skills/y/SKILL.md" -a -f "$FHOME/.claude/agents/a.md"
roda_script memoria.sh ligar
check "ligar de novo: nao restaura outra vez" test -z "$(grep 'Primeira vez neste PC' <<< "$OUT")"

rm -rf "$FHOME/.claude/skills/y"
roda
check "apagou de proposito: sai da copia ($(copia))" test -z "$(copia | grep -o skills/y)" -a -n "$(copia | grep -o skills/x)"

git clone -q "$ORIGIN" "${BASE}/outro" 2>/dev/null
mkdir -p "${BASE}/outro/backups/global/skills/w"
printf 'w\n' > "${BASE}/outro/backups/global/skills/w/SKILL.md"
git -C "${BASE}/outro" add -- backups 2>/dev/null
git -C "${BASE}/outro" commit -q -m 'do outro PC'
git -C "${BASE}/outro" push -q origin main 2>/dev/null
roda
check "o que so existe no outro PC continua na copia ($(copia))" test -n "$(copia | grep -o skills/w)"
rm -rf "$FHOME/.claude/agents"
roda
check "pasta inteira apagada: sai da copia so o que era deste PC ($(copia))" test -z "$(copia | grep -o agents/a.md)" -a -n "$(copia | grep -o skills/w)"

rm "$FHOME/.claude/capybara-enviados.txt" "$FHOME/.claude/CLAUDE.md"
roda
check "veio de uma versao sem a lista: na duvida, nao apaga ($(copia))" test -n "$(copia | grep -o CLAUDE.md)" -a -f "$FHOME/.claude/capybara-enviados.txt"

git -C "$MEM" config core.hooksPath .git/hooks
mkdir -p "$MEM/.git/hooks"
printf '#!/bin/sh\nexit 1\n' > "$MEM/.git/hooks/pre-commit"
chmod +x "$MEM/.git/hooks/pre-commit"
poe commands/c.md c
roda
check "commit falhou: avisa (ec $EC)" test "$EC" -eq 1
rm "$MEM/.git/hooks/pre-commit"
roda
check "commit que falhou vai no envio seguinte, mesmo sem novidade ($(copia))" test "$EC $(copia | grep -o commands/c.md)" = "0 commands/c.md"

mkdir -p "${BASE}/area de projetos/loja_virtual"
loja="$(real "${BASE}/area de projetos/loja_virtual")"
printf '{ "scan_roots": ["%s"] }\n' "$(real "${BASE}/area de projetos")" > "$RAIZ/sources.json"
. "$RAIZ/lib-paths.sh"
viva="$FHOME/.claude/projects/$(encode_name "$loja")/memory"
mkdir -p "$viva"
printf 'nota da loja\n' > "$viva/nota.md"
roda
check "memoria de projeto vai pra copia com o nome da pasta" test "$(no_origin backups/projects/loja_virtual/memory/nota.md)" = "nota da loja"
formata
roda_script memoria.sh ligar
check "PC formatado: a memoria do projeto volta pro lugar dela" test "$(cat "$viva/nota.md" 2>/dev/null)" = "nota da loja"

rm -rf "$MEM"
VAZIO="${BASE}/vazio.git"
git -c init.defaultBranch=main init -q --bare "$VAZIO"
roda_script memoria.sh ligar "$VAZIO"
ORIGIN="$VAZIO"
check "ligar com o endereco de um repositorio vazio: baixa e o primeiro envio chega ($(copia))" test "$EC $(copia | grep -o commands/c.md) $(grep -c 'rebase falhou' <<< "$OUT")" = "0 commands/c.md 0"

rm -rf "$MEM"
roda_script memoria.sh ligar "${BASE}/nao-existe.git"
check "ligar com endereco errado: diz o que fazer" test "$EC" -eq 1 -a -n "$(grep 'SEU-USUARIO/capybara-memory.git' <<< "$OUT")"

fim_da_suite test-sync-dois-pcs-sh
