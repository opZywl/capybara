#!/usr/bin/env bash
# test-instalador.sh - capybara.sh com Node, npm, Python e Electron de mentira: o que ele confere, instala e diz

set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sync-sandbox.sh"

ORIGEM="$BASE/origem"
PASTA="$BASE/pasta do capybara"
FERRAMENTAS="$BASE/ferramentas"
DIST="$PASTA/widget/node_modules/electron/dist"
rm -f "$BIN/git"
mkdir -p "$ORIGEM/widget" "$ORIGEM/claude-swap" "$FHOME/.claude/projects" "$FERRAMENTAS"

if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then
    CAMINHO="$BIN:$(dirname "$GIT_REAL"):/usr/bin:/bin"
else
    for f in bash sh env git cat chmod cmp cp date dirname grep head mkdir mktemp mv nohup rm sed sha256sum shasum sleep tail tr uname wc find; do
        real_dele="$(command -v "$f")" && ln -s "$real_dele" "$FERRAMENTAS/$f"
    done
    CAMINHO="$BIN:$FERRAMENTAS"
fi

DORME="$(command -v sleep)"
falso() {
    {
        echo '#!/usr/bin/env bash'
        echo "echo \"$1 \$*\" >> \"$BIN/chamadas.txt\""
        cat
    } > "$BIN/$1"
    chmod +x "$BIN/$1"
}

npm_falso() {
    falso npm <<EOS
[[ "$1" == 1 ]] || exit $2
mkdir -p node_modules/electron/dist
echo '{}' > node_modules/electron/package.json
printf '#!/usr/bin/env bash\necho "electron \$*" >> "$BIN/chamadas.txt"\n[[ -f "$BIN/quebra" ]] && { cat "$BIN/quebra"; exit 3; }\n$DORME 4\n' > node_modules/electron/dist/electron
chmod +x node_modules/electron/dist/electron
exit $2
EOS
}

instala() {
    rm -f "$BIN/chamadas.txt"
    OUT="$(HOME="$FHOME" PATH="$CAMINHO" OSTYPE=linux-gnu bash "$PASTA/capybara.sh" "$@" 2>&1)"
    EC=$?
    CHAMADAS="$(cat "$BIN/chamadas.txt" 2>/dev/null)"
}
diz() { grep -q -- "$1" <<< "$OUT"; }
chamou() { grep -q -- "$1" <<< "$CHAMADAS"; }
nao_chamou() { ! chamou "$1"; }
publica() {
    git -C "$ORIGEM" add -- . 2>/dev/null
    git -C "$ORIGEM" commit -q -m "$1"
}

falso sleep <<< "exec $DORME 0.2"
for f in capybara.sh update.sh lib-paths.sh .gitattributes; do cp "$REPO_ROOT/$f" "$ORIGEM/$f"; done
printf 'node_modules/\n' > "$ORIGEM/.gitignore"
printf '{ "versao": 1 }\n' > "$ORIGEM/widget/package-lock.json"
printf 'x\n' > "$ORIGEM/claude-swap/pyproject.toml"
git -c init.defaultBranch=main init -q "$ORIGEM"
publica primeira
git clone -q "$ORIGEM" "$PASTA" 2>/dev/null

instala
check "sem Node.js: diz qual falta e para (ec $EC)" test "$EC" -eq 1 -a -n "$(grep '\[X\] Falta o Node.js' <<< "$OUT")" -a -n "$(grep 'Parei aqui' <<< "$OUT")"

falso node <<< 'if [[ "$1" == -v ]]; then echo v18.20.0; else exit 1; fi'
instala
check "Node.js antigo: diz a versao que precisa e para (ec $EC)" test "$EC" -eq 1 -a -n "$(grep 'v18.20.0 e antigo demais.*22.12' <<< "$OUT")"

falso node <<< '[[ "$1" == -v ]] && echo v22.12.0; exit 0'
npm_falso 0 1
instala
check "npm install falhou na primeira vez: para (ec $EC)" test "$EC" -eq 1 -a -n "$(grep '\[X\] O npm install falhou' <<< "$OUT")"

npm_falso 1 0
instala
check "primeira vez, sem Python: instala as dependencias e abre (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'npm install --no-save' <<< "$CHAMADAS")" -a -n "$(grep '^electron widget' <<< "$CHAMADAS")"
check "sem Python: avisa" diz '\[AVISO\] Nao achei o Python 3.12'

falso python3 <<< '[[ "$*" == *version_info* ]] && exit 1; echo "cswap 9.9.9"'
instala
check "Python antigo: nao tenta instalar" test -n "$(grep '\[AVISO\] Nao achei o Python 3.12' <<< "$OUT")" -a -z "$(grep 'pip install' <<< "$CHAMADAS")"
check "dependencias em dia: nao roda npm de novo" nao_chamou '^npm'

falso python3 <<< 'exit 0'
instala
check "Python certo, sem pipx: usa o pip" chamou 'python3 -m pip install --user ./claude-swap'
check "e mostra a pasta do PATH" diz '.local/bin no PATH'
falso python3 <<< '[[ "$*" == *"pip install"* ]] && exit 1; exit 0'
instala
check "pip recusado pelo sistema: ensina o pipx e abre assim mesmo (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'Instale o pipx' <<< "$OUT")" -a -n "$(grep '^electron widget' <<< "$CHAMADAS")"
falso pipx <<< 'exit 0'
instala
check "com pipx: usa ele, com o Python certo" chamou 'pipx install --python python3 ./claude-swap'
check "com pipx: nao chama o pip" nao_chamou 'pip install --user'
falso cswap <<< 'echo "cswap 1.0.0"'
instala --sem-cswap
check "--sem-cswap sobrevive a atualizacao (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'Pulado por --sem-cswap' <<< "$OUT")"

sed 's/^dependencias$/echo VERSAO NOVA\n&/' "$REPO_ROOT/capybara.sh" > "$ORIGEM/capybara.sh"
printf '{ "versao": 2 }\n' > "$ORIGEM/widget/package-lock.json"
publica 'feat: (widget) novidade de teste'
instala
check "versao nova do proprio instalador: segue por ela (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'novidade de teste' <<< "$OUT")" -a "$(grep -c 'VERSAO NOVA' <<< "$OUT")" -eq 1
check "dependencias mudaram na versao nova: roda npm" chamou 'npm install --no-save'
check "cswap ja instalado: nao reinstala" test -n "$(grep 'cswap 1.0.0 ja instalado' <<< "$OUT")" -a -z "$(grep 'install .*claude-swap' <<< "$CHAMADAS")"

echo 'FATAL: The SUID sandbox helper binary was found, but is not configured correctly: chrome-sandbox' > "$BIN/quebra"
instala
check "o Electron nao abriu: mostra o motivo e o que fazer (ec $EC)" test "$EC" -eq 1 -a -n "$(grep 'SUID sandbox helper' <<< "$OUT")" -a -n "$(grep 'sudo chmod 4755' <<< "$OUT")"
rm -f "$BIN/quebra"

echo outra > "$PASTA/widget/node_modules/.capybara-lock.json"
npm_falso 0 1
rm -rf "$PASTA/.git"
instala
check "pasta sem git e npm sem rede, com o widget ja instalado: avisa e abre (ec $EC)" test "$EC" -eq 0 -a -n "$(grep 'nao veio de um git clone' <<< "$OUT")" -a -n "$(grep '\[AVISO\] O npm install falhou' <<< "$OUT")"

fim_da_suite test-instalador-sh
