#!/usr/bin/env bash
# test-update.sh - update.sh --so-baixar: baixa a versao nova sem perder nem travar o que a pessoa mudou na pasta

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"

ORIGEM="$BASE/origem"
PASTA="$BASE/pasta do capybara"
printf '[user]\n\tname = Teste\n\temail = teste@example.invalid\n[core]\n\tautocrlf = false\n' > "$GIT_CONFIG_GLOBAL"

escreve_origem() {
    printf '%b' "$2" > "$ORIGEM/$1"
    git -C "$ORIGEM" add -- . 2>/dev/null
    git -C "$ORIGEM" commit -q -m "$3"
}
atualiza() {
    [[ $# -gt 0 ]] || set -- --so-baixar
    OUT="$(HOME="$FHOME" bash "$PASTA/update.sh" "$@" 2>&1)"
    EC=$?
}
diz() { grep -q -- "$1" <<< "$OUT"; }
na_pasta() { cat "$PASTA/$1" 2>/dev/null; }
parado() { [[ -d "$PASTA/.git/rebase-merge" || -d "$PASTA/.git/rebase-apply" ]]; }

mkdir -p "$ORIGEM"
for f in update.sh lib-paths.sh .gitattributes; do cp "$REPO_ROOT/$f" "$ORIGEM/$f"; done
git -c init.defaultBranch=main init -q "$ORIGEM"
escreve_origem nota.md 'linha 1\nlinha 2\n' primeira
git clone -q "$ORIGEM" "$PASTA" 2>/dev/null

atualiza
check "nada novo: diz isso (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'ja esta na versao mais nova' <<< "$OUT")"

printf 'arquivo meu' > "$PASTA/minha.md"
printf '# ajuste meu\n' >> "$PASTA/update.sh"
escreve_origem nota.md 'linha 1 nova\nlinha 2\n' 'feat: (nota) linha nova'
atualiza
check "mudanca sem commit na pasta: baixa mesmo assim (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'feat: (nota) linha nova' <<< "$OUT")" -a -n "$(grep 'linha 1 nova' "$PASTA/nota.md")"
check "e o que a pessoa mudou continua la" test "$(na_pasta minha.md) $(grep -c '# ajuste meu' "$PASTA/update.sh")" = "arquivo meu 1"
git -C "$PASTA" checkout -q -- update.sh

printf 'linha 1 minha\nlinha 2\n' > "$PASTA/nota.md"
escreve_origem nota.md 'linha 1 deles\nlinha 2\n' 'fix: (nota) mesma linha'
atualiza
check "mesma linha, sem commit: fica com a nova, sem marca de conflito (ec $EC)" test "$EC $(na_pasta nota.md | head -1) $(git -C "$PASTA" ls-files --unmerged)" = "0 linha 1 deles "
check "e a minha fica guardada, com o caminho para ver" test -n "$(git -C "$PASTA" stash show -p | grep 'linha 1 minha')" -a -n "$(grep 'git stash show -p' <<< "$OUT")"

printf 'linha 1 do meu commit\nlinha 2\n' > "$PASTA/nota.md"
git -C "$PASTA" commit -q -m 'meu commit' -- nota.md
MEU="$(git -C "$PASTA" rev-parse HEAD)"
printf '# outro ajuste\n' >> "$PASTA/update.sh"
escreve_origem nota.md 'linha 1 deles 2\nlinha 2\n' 'fix: (nota) mesma linha outra vez'
atualiza
check "commit meu na mesma linha: desiste e deixa tudo como estava (ec $EC)" test "$EC $(git -C "$PASTA" rev-parse HEAD) $(na_pasta nota.md | head -1) $(grep -c '# outro ajuste' "$PASTA/update.sh") $(parado && echo parado)" = "1 $MEU linha 1 do meu commit 1 "
check "e diz o que fazer" diz 'git pull --rebase origin main'

git -C "$PASTA" stash -q
git -C "$PASTA" pull --rebase origin main >/dev/null 2>&1
atualiza
check "rebase ja parado pela pessoa: nao mexe nele (ec $EC)" test "$EC $(parado && echo parado) $(grep -c 'rebase parado' <<< "$OUT")" = "1 parado 1"
git -C "$PASTA" rebase --abort

atualiza --so-baixar --force-clean
check "--force-clean nao joga fora commit, so mudanca solta (ec $EC)" test "$EC $(git -C "$PASTA" rev-parse HEAD)" = "1 $MEU" -a ! -e "$PASTA/minha.md"
git -C "$PASTA" reset -q --hard origin/main

{ echo '#!/usr/bin/env bash'; for i in $(seq 1 60); do echo "# linha nova $i"; done; tail -n +2 "$REPO_ROOT/update.sh"; echo 'echo NAO DEVIA RODAR'; } > "$ORIGEM/update.sh"
git -C "$ORIGEM" commit -q -m 'fix: (update) muda o proprio update.sh' -- update.sh
atualiza
check "o update.sh troca a si mesmo sem rodar pedaco do novo (ec $EC)" test "$EC $(grep -c 'muda o proprio' <<< "$OUT") $(grep -c 'NAO DEVIA' <<< "$OUT")" = "0 1 0"

git -C "$PASTA" remote set-url origin "$BASE/nao-existe"
atualiza
check "sem conseguir baixar: diz o motivo e sai com erro (ec $EC)" test "$EC" -eq 1 -a -n "$(grep 'Nao deu para baixar a versao nova' <<< "$OUT")" -a -n "$(grep 'nao-existe' <<< "$OUT")"
atualiza --no-setup
check "update inteiro sem conseguir baixar: para no primeiro passo (ec $EC)" test "$EC $(grep -c '1/4' <<< "$OUT") $(grep -c '2/4' <<< "$OUT")" = "1 1 0"

rm -rf "$PASTA/.git"
atualiza
check "pasta baixada como ZIP: explica (ec $EC)" test "$EC" -eq 1 -a -n "$(grep 'nao veio de um git clone' <<< "$OUT")"

fim_da_suite test-update-sh
