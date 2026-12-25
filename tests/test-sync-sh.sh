#!/usr/bin/env bash
# test-sync-sh.sh - sync.sh em repositorios de mentira: trava, nova passada, envio desligado e conflito entre dois PCs

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"

no_log() { grep -c -- "$1" "$LOGS/sync.log" 2>/dev/null || true; }
tem_backup() { [[ -n "$(find "$MEM/backups" -name a.md 2>/dev/null)" ]]; }

mkdir -p "$TRAVA"
echo "$$ $(date +%s)" > "$TRAVA/info"
roda --pull-first
check "ocupado: sai com 0 (veio $EC)" test "$EC" -eq 0
check "ocupado: avisa que outro sync esta rodando" grep -q "Outro sync em andamento" <<< "$OUT"
check "ocupado: nao chama git ($(chamadas))" test "$(chamadas)" -eq 0
check "ocupado: nao copia nada" test ! -d "$MEM/backups"
check "ocupado: marca nova passada" test -f "$PENDENTE"
check "ocupado: registra no log" test "$(no_log ocupado)" -eq 1
check "ocupado: nao mexe na trava de quem esta rodando" grep -q "^$$ " "$TRAVA/info"

bash -c 'exit 0' &
MORTO=$!
wait "$MORTO"
echo "$MORTO $(date +%s)" > "$TRAVA/info"
roda --pull-first
check "trava de pid morto: assume e roda (ec $EC)" test "$EC" -eq 0
check "trava de pid morto: copia e commita" tem_backup
check "trava de pid morto: avisa no log" test "$(no_log 'trava velha')" -eq 1
check "fim normal: solta a trava" test ! -e "$TRAVA"

mkdir -p "$TRAVA"
echo "$$ 0" > "$TRAVA/info"
touch -t 202001010000 "$TRAVA"
roda --pull-first
check "trava velha (dono vivo ha muito tempo): assume e roda (ec $EC)" test "$EC" -eq 0
check "trava velha: avisa no log" test "$(no_log 'trava velha')" -eq 2
check "trava velha: solta no fim" test ! -e "$TRAVA"

antes="$(no_log '] no-op$')"
SBX_PENDENTE="$PENDENTE" roda --pull-first
depois="$(no_log '] no-op$')"
check "pedido durante a passada: faz mais uma passada ($((depois - antes)) sem mudanca)" test "$((depois - antes))" -eq 2
check "pedido durante a passada: consome o sync.pending" test ! -f "$PENDENTE"

rm -f "$LOGS/sync.log"
roda --dry-run
check "dry-run nao usa trava nem log" test "$EC" -eq 0 -a ! -f "$LOGS/sync.log" -a ! -e "$TRAVA"

antes="$(commits)"
printf 'memoria nova\n' > "$FHOME/.claude/projects/c--fake-proj/memory/nova.md"
printf '{"scan_roots": [], "sync": false}\n' > "$RAIZ/sources.json"
for modo in "" --background --pull-first; do
    roda $modo
    check "desligado (${modo:-sem opcao}): sai com 0 sem chamar git ($(chamadas))" test "$EC" -eq 0 -a "$(chamadas)" -eq 0
done
check "desligado: ensina a ligar" grep -q "memoria.sh ligar" <<< "$OUT"
check "desligado: nao copia" test -z "$(find "$MEM/backups" -name nova.md)"
printf '{"scan_roots": [], "sync": true}\n' > "$RAIZ/sources.json"
roda
check "ligado de novo: envia (ec $EC)" test "$EC" -eq 0 -a "$(commits)" -eq "$((antes + 1))"
check "nada de memoria no repo capybara" test ! -e "$RAIZ/backups"
printf '{"scan_roots": [], "sync": "false"}\n' > "$RAIZ/sources.json"
roda
check "sync entre aspas tambem desliga ($(chamadas))" test "$EC" -eq 0 -a "$(chamadas)" -eq 0
printf '{"scan_roots": [], "sync": true}\n' > "$RAIZ/sources.json"

printf 'daqui 1\n' > "$FHOME/.claude/CLAUDE.md"
roda
outro_pc_muda 'do outro'
sem_rede
printf 'daqui 2\n' > "$FHOME/.claude/CLAUDE.md"
roda --no-pull
check "sem rede: o commit fica guardado e o sync avisa (ec $EC)" test "$EC" -eq 1
preso="$(git -C "$MEM" rev-parse HEAD)"
com_rede
printf 'daqui 3\n' > "$FHOME/.claude/CLAUDE.md"
roda
check "conflito: o sync termina e envia a versao daqui (ec $EC)" test "$EC" -eq 0 -a "$(no_origin backups/global/CLAUDE.md)" = "daqui 3"
check "conflito: volta pra main, sem rebase pela metade" test "$(git -C "$MEM" symbolic-ref --short HEAD 2>/dev/null)" = main -a ! -d "$MEM/.git/rebase-merge"
check "conflito: os commits daqui ficam num ramo" test "$(git -C "$MEM" for-each-ref --format='%(objectname)' 'refs/heads/conflito-*')" = "$preso"
sem_rede
printf 'daqui 4\n' > "$FHOME/.claude/CLAUDE.md"
roda --no-pull
com_rede
roda
check "commit parado vai no sync seguinte, mesmo sem novidade (ec $EC)" test "$EC" -eq 0 -a "$(no_origin backups/global/CLAUDE.md)" = "daqui 4"

printf '{"memory_repo": "%s/nao-existe"}\n' "$BASE" > "$RAIZ/sources.json"
roda
check "sem o capybara-memory: falha e diz onde procurou" test "$EC" -eq 1
check "sem o capybara-memory: mostra o caminho" grep -q "nao-existe" <<< "$OUT"

fim_da_suite test-sync-sh
