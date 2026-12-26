#!/usr/bin/env bash
# test-dois-pcs-casos.sh - dois PCs, casos em que a copia ficava para tras ou algo sumia sem aviso

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"
. "$REPO_ROOT/lib-paths.sh"

for f in setup.sh restore.sh; do cp "$REPO_ROOT/$f" "$RAIZ/$f"; done
rm -rf "$FHOME/.claude/projects"
LOJA="$BASE/proj/loja"
mkdir -p "$LOJA/.claude/skills/da-loja"
printf 'skill da loja\n' > "$LOJA/.claude/skills/da-loja/SKILL.md"
printf '{"scan_roots": ["%s"], "extra_projects": {}}\n' "$(real "$BASE/proj")" > "$RAIZ/sources.json"

poe() { mkdir -p "$(dirname "$FHOME/.claude/$1")"; printf '%s\n' "$2" > "$FHOME/.claude/$1"; }
le() { cat "$FHOME/.claude/$1" 2>/dev/null; }
global() { no_origin "backups/global/$1"; }

DA_LOJA="projects/$(encode_name "$(real "$LOJA")")"
NOTA="$DA_LOJA/memory/nota.md"
FUNDA="$DA_LOJA/memory/sub/funda.md"
NA_COPIA=backups/projects/loja

poe CLAUDE.md 'regras 1'
poe settings.json '{"a":1}'
poe agents/unico.md 'agente'
poe "$FUNDA" 'nota em subpasta'
roda
check "PC 1 envia (ec $EC)" test "$EC $(no_origin "$NA_COPIA/memory/sub/funda.md")" = "0 nota em subpasta"

cria_pc2 "$BASE/proj"
roda_script setup.sh
check "memoria em subpasta chega ao PC 2 (ec $EC)" test "$(le "$FUNDA")" = "nota em subpasta"
rm -rf "$FHOME/.claude/$DA_LOJA/memory"
roda_script restore.sh loja
check "restore traz a subpasta de volta (ec $EC)" test "$EC $(le "$FUNDA")" = "0 nota em subpasta"

poe settings.json '{"b":2}'
roda
usa_pc 1
roda
check "settings.json diferente em cada PC nao vira aviso de arquivo novo (ec $EC)" test "$EC $(grep -c 'mudaram em outro PC' <<< "$OUT")" = "0 0"

rm -f "$FHOME/.claude/agents/unico.md"
roda
check "agente apagado sai da copia mesmo quando era o ultimo da pasta" test -z "$(global agents/unico.md)"
roda_script setup.sh
check "e nao volta no setup" test -z "$(le agents/unico.md)"
usa_pc 2
roda
check "nem e reenviado pelo PC 2, que ainda tem o dele" test -z "$(global agents/unico.md)" -a -n "$(le agents/unico.md)"

usa_pc 1
rm -rf "$LOJA/.claude"
roda
check "projeto baixado de novo, sem a pasta .claude: a skill dele continua na copia" test "$(no_origin "$NA_COPIA/skills/da-loja/SKILL.md")" = "skill da loja"

poe "$NOTA" 'escrita no PC 1, sem internet'
git -C "$MEM" remote set-url origin "$ORIGIN-fora"
roda
check "sem internet, o envio avisa que nao subiu (ec $EC)" test "$EC" -ne 0
git -C "$MEM" remote set-url origin "$ORIGIN"
usa_pc 2
poe "$NOTA" 'escrita no PC 2'
roda
usa_pc 1
roda
check "nota nova que nao tinha subido vai no envio seguinte (ec $EC)" test "$(no_origin "$NA_COPIA/memory/nota.md")" = "escrita no PC 1, sem internet"
check "e a do outro PC continua no historico" test -n "$(git -C "$ORIGIN" log -p --all | grep 'escrita no PC 2')"
roda_script setup.sh
check "e o setup nao troca a nota deste PC" test "$(le "$NOTA")" = "escrita no PC 1, sem internet"

poe CLAUDE.md 'regras 2'
: > "$MEM/.git/index.lock"
roda
check "git add recusado: sai com erro e diz que nada foi (ec $EC)" test "$EC $(grep -c 'git add falhou, nada foi enviado' <<< "$OUT")" = "1 1"
rm -f "$MEM/.git/index.lock"
roda
check "e o envio seguinte leva (ec $EC)" test "$EC $(global CLAUDE.md)" = "0 regras 2"

git -c init.defaultBranch=main init -q "$FHOME/.claude/skills/clonada"
printf 'baixada com git\n' > "$FHOME/.claude/skills/clonada/SKILL.md"
git -C "$FHOME/.claude/skills/clonada" add -- . 2>/dev/null
git -C "$FHOME/.claude/skills/clonada" commit -q -m skill
roda
check "skill baixada com git clone chega como arquivo (ec $EC)" test "$EC $(global skills/clonada/SKILL.md)" = "0 baixada com git"
check "sem levar o .git dela" test -z "$(git -C "$ORIGIN" ls-tree -r --name-only main | grep '/\.git')"

cp -r "$FHOME/.claude/skills/clonada/.git" "$MEM/backups/global/skills/clonada/.git"
git -C "$MEM" rm -r -q --cached -- backups/global/skills/clonada
git -C "$MEM" -c advice.addEmbeddedRepo=false add -- backups/global/skills/clonada 2>/dev/null
git -C "$MEM" commit -q -m 'como a versao antiga enviava'
git -C "$MEM" push -q origin main 2>/dev/null
check "a copia antiga so tinha um ponteiro" test "$(git -C "$ORIGIN" ls-tree main backups/global/skills/clonada | cut -c1-13)" = "160000 commit"
roda
check "copia que ficou assim se conserta no envio (ec $EC)" test "$EC $(global skills/clonada/SKILL.md)" = "0 baixada com git"
rm -rf "$FHOME/.claude/skills/clonada"
poe CLAUDE.md 'regras 3'
roda
check "apagada a skill clonada, o envio continua funcionando (ec $EC)" test "$EC $(global CLAUDE.md) $(global skills/clonada/SKILL.md)" = "0 regras 3 "

rm -rf "$FHOME/.claude/skills"
mkdir -p "$BASE/dotfiles/skills/em-link"
printf 'skill em link\n' > "$BASE/dotfiles/skills/em-link/SKILL.md"
if ln -s "$BASE/dotfiles/skills" "$FHOME/.claude/skills" 2>/dev/null && [[ -L "$FHOME/.claude/skills" ]]; then
    roda
    check "pasta de skills em link tambem vai (ec $EC)" test "$EC $(global skills/em-link/SKILL.md)" = "0 skill em link"
fi

fim_da_suite test-dois-pcs-casos-sh
