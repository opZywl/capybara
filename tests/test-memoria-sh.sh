#!/usr/bin/env bash
# test-memoria-sh.sh - memoria.sh liga e desliga sem perder settings.json nem memoria, e update.sh aguenta conflito

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"

for f in memoria.sh install-hook.sh uninstall-hook.sh setup.sh update.sh status.sh; do cp "$REPO_ROOT/$f" "$RAIZ/$f"; done
printf 'logs/\nsources.json\n' > "$RAIZ/.gitignore"
git -c init.defaultBranch=main init -q --bare "${BASE}/capybara.git"
git -c init.defaultBranch=main init -q "$RAIZ"
git -C "$RAIZ" remote add origin "${BASE}/capybara.git"
git -C "$RAIZ" add -- . 2>/dev/null
git -C "$RAIZ" commit -q -m codigo
git -C "$RAIZ" push -q origin main 2>/dev/null

SETTINGS="$FHOME/.claude/settings.json"
CLAUDE_MD="$FHOME/.claude/CLAUDE.md"
mkdir -p "$MEM/backups/global" "$MEM/backups/projects/fake-proj/memory"
printf 'do backup\n' > "$MEM/backups/global/CLAUDE.md"
printf 'so no backup\n' > "$MEM/backups/projects/fake-proj/memory/antiga.md"
printf 'C:\\fake\\proj' > "$MEM/backups/projects/fake-proj/SOURCE.txt"
git -C "$MEM" add -- backups 2>/dev/null
git -C "$MEM" commit -q -m 'do outro PC'
git -C "$MEM" push -q origin main 2>/dev/null
printf 'deste PC\n' > "$CLAUDE_MD"

le_settings() { python3 -c 'import json, sys; d = json.load(open(sys.argv[1], encoding="utf-8")); print(eval(sys.argv[2]))' "$SETTINGS" "$1" 2>&1; }
printf '\xef\xbb\xbf{"model": "x \xf0\x9f\xa6\xab", "hooks": {"SessionEnd": [{"matcher": ".*", "hooks": [{"type": "command", "command": "cmd /c \\"C:\\\\x\\\\sync.cmd\\" --background"}]}, {"hooks": [{"type": "command", "command": "meu.sh"}]}]}}' > "$SETTINGS"

roda_script memoria.sh desligar
check "desligar: sai com 0 (veio $EC)" test "$EC" -eq 0
check "desligar: tira o hook do sync.cmd e deixa o resto" test "$(le_settings "len(d['model']), [h['command'] for e in d['hooks']['SessionEnd'] for h in e['hooks']]")" = "(3, ['meu.sh'])"
check "desligar: trava o push" test "$(git -C "$MEM" config remote.origin.pushurl)" = "envio-de-memorias-desligado-neste-pc"
rm "$RAIZ/sources.json"
roda_script memoria.sh
check "sources.json sumiu: continua desligado" grep -q "desligadas neste PC" <<< "$OUT"

antes="$(commits)"
roda_script memoria.sh ligar
check "ligar: sai com 0 e ja envia (ec $EC)" test "$EC" -eq 0 -a "$(commits)" -eq "$((antes + 1))"
check "ligar: hook no formato que o Claude Code aceita" test "$(le_settings "d['hooks']['SessionEnd'][-1]['hooks'][0]['command'].endswith('sync.sh\" --background')")" = True
check "ligar pela primeira vez: restaura o que estava guardado" test "$(cat "$CLAUDE_MD")" = "do backup"
check "ligar pela primeira vez: a versao daqui fica guardada" test "$(cat "$FHOME"/.claude/capybara-antes/*/CLAUDE.md 2>/dev/null)" = "deste PC"
check "ligar: nao apaga do GitHub memoria que so existe la" test "$(no_origin backups/projects/fake-proj/memory/antiga.md)" = "so no backup"

roda_script memoria.sh desligar
printf 'mudado desligado\n' > "$CLAUDE_MD"
roda_script memoria.sh ligar
check "religar: manda o que mudou, sem restaurar por cima (ec $EC)" test "$(cat "$CLAUDE_MD") $(no_origin backups/global/CLAUDE.md)" = "mudado desligado mudado desligado"

outro_pc_muda 'do outro'
sem_rede
printf 'daqui\n' > "$CLAUDE_MD"
roda --no-pull
roda_script update.sh
check "update com conflito e sem rede: para antes do setup (ec $EC)" test "$EC" -eq 1 -a "$(cat "$CLAUDE_MD")" = "daqui"
com_rede
roda
outro_pc_muda 'do outro 2'
sem_rede
printf 'daqui 2\n' > "$CLAUDE_MD"
roda --no-pull
com_rede
roda_script update.sh
check "update com conflito: junta e termina, sem marca de conflito (ec $EC)" test "$EC $(cat "$CLAUDE_MD") $(no_origin backups/global/CLAUDE.md)" = "0 daqui 2 daqui 2"

propria="$(find "$FHOME/.claude/projects" -mindepth 1 -maxdepth 1 -type d -name '*-capybara' | head -1)/memory"
for nome in minha.md capybara__fake-proj__antiga.md capybara__capybara__fake-proj__antiga.md capybara__fake-proj__sem-original.md; do echo "$nome" > "$propria/$nome"; done
for _ in 1 2; do
    roda --no-pull
    roda_script setup.sh
done
nomes="$(ls "$propria" | LC_ALL=C sort | tr '\n' ' ')"
check "setup repetido: nao duplica memoria (${nomes})" test "$nomes" = "MEMORY.md capybara__fake-proj__sem-original.md capybara__minha.md fake-proj__a.md fake-proj__antiga.md minha.md "
na_copia="$(git -C "$ORIGIN" ls-tree -r --name-only main -- backups/projects/capybara/memory)"
check "sync: a copia consolidada nao volta pro GitHub" test -n "$(grep memory/minha.md <<< "$na_copia")" -a -z "$(grep __ <<< "$na_copia")"

rm -rf "$MEM"
rm "$CLAUDE_MD"
roda_script memoria.sh ligar
check "PC novo: baixa, restaura e nao apaga nada do GitHub (ec $EC)" test "$(cat "$CLAUDE_MD" 2>/dev/null) $(no_origin backups/global/CLAUDE.md)" = "daqui 2 daqui 2"

printf '{ quebrado' > "$SETTINGS"
roda_script install-hook.sh
check "settings.json quebrado: install-hook para sem mexer nele (ec $EC)" test "$EC" -ne 0 -a "$(cat "$SETTINGS")" = "{ quebrado"
: > "$SETTINGS"
roda_script install-hook.sh
check "settings.json vazio: install-hook grava o hook (ec $EC)" test "$EC $(grep -c 'sync.sh' "$SETTINGS")" = "0 1"
for ruim in '{ quebrado' ''; do
    printf '%s' "$ruim" > "$RAIZ/sources.json"
    roda
    check "sources.json ruim ('$ruim'): na duvida nao envia ($(chamadas))" test "$EC" -eq 1 -a "$(chamadas)" -eq 0
done

fim_da_suite test-memoria-sh
