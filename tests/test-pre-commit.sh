#!/usr/bin/env bash
# test-pre-commit.sh - Testa hooks/pre-commit num repo temporario com segredos FALSOS montados aqui
# PRE_COMMIT_HOOK=<caminho> testa outra copia do hook (ex.: a versao antiga)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="${PRE_COMMIT_HOOK:-${REPO_ROOT}/hooks/pre-commit}"
PUSH="${REPO_ROOT}/hooks/pre-push"
BASE="$(mktemp -d "${TMPDIR:-/tmp}/capybara-pre-commit.XXXXXX")"
trap 'rm -rf "$BASE"' EXIT

PASSED=0
FAILED=0
N=0
R=""
OUT=""
EC=0

check() {
    local nome="$1"
    shift
    if "$@"; then
        PASSED=$((PASSED + 1))
    else
        FAILED=$((FAILED + 1))
        echo "FAIL: $nome"
        [[ -n "$OUT" ]] && printf '%s\n' "$OUT" | sed 's/^/    /' | head -20
    fi
}

rep() {
    local s
    printf -v s '%*s' "$2" ''
    printf '%s' "${s// /$1}"
}

novo_repo() {
    N=$((N + 1))
    R="${BASE}/r${N}"
    git -c init.defaultBranch=main init -q "$R"
    git -C "$R" config user.email teste@exemplo.invalid
    git -C "$R" config user.name teste
    git -C "$R" config core.autocrlf false
}

poe() {
    mkdir -p "$(dirname "${R}/$1")"
    printf '%s\n' "$2" > "${R}/$1"
    git -C "$R" --literal-pathspecs add -- "$1"
}

roda() {
    OUT="$(cd "$R" && bash "$HOOK" 2>&1)"
    EC=$?
}

bloqueia() {
    local nome="$1" padrao="$2" arquivo="$3" conteudo="$4"
    novo_repo
    poe "$arquivo" "$conteudo"
    roda
    check "$nome: sai com 1" test "$EC" -eq 1
    check "$nome: cita $padrao em $arquivo" grep -qF "BLOQUEADO: ${padrao} detectado em ${arquivo}" <<<"$OUT"
}

libera() {
    local nome="$1" arquivo="$2" conteudo="$3"
    novo_repo
    poe "$arquivo" "$conteudo"
    roda
    check "$nome: sai com 0" test "$EC" -eq 0
    check "$nome: sem BLOQUEADO" bash -c '! grep -q BLOQUEADO <<<"$1"' _ "$OUT"
}

TRACOS='-----'
B64="$(rep A 30)$(rep b 30)"
UUID="0123abcd-4567-89ab-cdef-$(rep 7 12)"
ESQ='postgres'

echo "[test-pre-commit] hook: $HOOK"

novo_repo
roda
check "nada staged: sai com 0" test "$EC" -eq 0

libera "arquivo limpo" "docs/nota.md" "texto comum sem segredo, task-runner e redis://localhost:6379"
bloqueia "chave privada" SSH_PRIV_KEY "k.txt" "${TRACOS}BEGIN OPENSSH PRIVATE KEY${TRACOS}"
bloqueia "chave publica longa" SSH_PUB_BLOB "k.pub" "ssh-ed25519 ${B64} eu@maquina"
bloqueia "chave OpenAI" OPENAI_KEY "a.env" "OPENAI=sk-proj-$(rep x 24)"
bloqueia "chave Anthropic" ANTHROPIC_KEY "b.env" "KEY=sk-ant-api03-$(rep y 30)"
bloqueia "token GitHub" GH_TOKEN "c.txt" "ghp_$(rep Z 36)"
bloqueia "token fino do GitHub" GH_TOKEN "c2.txt" "github_pat_11$(rep Z 20)_$(rep Y 59)"
bloqueia "token Slack" SLACK_TOKEN "d.txt" "xoxb-$(rep 1 10)-$(rep q 12)"
bloqueia "chave AWS" AWS_KEY_ID "e.txt" "id=AKIA$(rep Q 16)"
bloqueia "URL com senha" URL_CREDS "f.txt" "${ESQ}://usuario:senha@host:5432/db"
bloqueia "UUID em token= na query" UUID_TOKEN "g.ps1" "https://api.exemplo/tickets?token=${UUID}&id=1"
bloqueia "UUID em SecureString" UUID_TOKEN "i.ps1" "\$s = ConvertTo-SecureString '${UUID}' -AsPlainText"
bloqueia "nome com espaco" AWS_KEY_ID "pasta x/nota com espaco.md" "AKIA$(rep W 16)"
bloqueia "nome com colchete" AWS_KEY_ID "notas/a[1].md" "AKIA$(rep E 16)"

libera "quase AWS (15 chars)" "j.txt" "AKIA$(rep R 15)"
libera "sk- colado em palavra" "k.txt" "xsk-proj-$(rep T 24)"
libera "UUID sem contexto" "l.json" "{\"id\": \"${UUID}\"}"
libera "README na allowlist" "README.md" "AKIA$(rep P 16)"
libera "hooks/pre-commit na allowlist" "hooks/pre-commit" "AKIA$(rep P 16)"
libera "claude-swap na allowlist" "claude-swap/a.txt" "AKIA$(rep P 16)"

for f in backups/projects/x/memory/a.md pasta/memory/b.md chats/s.jsonl memory/c.md "docs/memory/anotação.md"; do
    novo_repo
    poe "$f" "texto comum"
    roda
    check "memoria em $f: sai com 1" test "$EC" -eq 1
    check "memoria em $f: diz pra onde vai" grep -qF "o lugar dela e o capybara-memory" <<<"$OUT"
done
libera "nota que so fala de memoria" "docs/memory.md" "texto comum"

novo_repo
poe "docs/nota.md" "texto comum"
git -C "$R" commit -qm base
mkdir -p "${R}/docs/memory"
git -C "$R" mv docs/nota.md docs/memory/nota.md
roda
check "arquivo movido pra memory/: sai com 1" test "$EC" -eq 1
bloqueia "nome com acento" AWS_KEY_ID "notas/anotação.md" "AKIA$(rep N 16)"
libera "nome com acento e texto comum" "notas/açaí.md" "texto comum"

if [[ -f "$PUSH" ]]; then
    novo_repo
    git -c init.defaultBranch=main init -q --bare "${BASE}/remoto.git"
    mkdir -p "${R}/ganchos"
    cp "$PUSH" "${R}/ganchos/pre-push"
    chmod +x "${R}/ganchos/pre-push"
    git -C "$R" config core.hooksPath ganchos
    git -C "$R" remote add origin "${BASE}/remoto.git"
    empurra() {
        OUT="$(git -C "$R" push origin "$@" 2>&1)"
        EC=$?
    }
    poe "leia.md" "texto comum"
    git -C "$R" commit -qm base
    empurra main
    check "push sem memoria: passa" test "$EC" -eq 0
    LIMPO="$(git -C "$R" rev-parse HEAD)"
    poe "backups/projects/ação/memory/a.md" "texto comum"
    git -C "$R" commit -qm memoria
    empurra main
    check "push com memoria: recusado" test "$EC" -ne 0
    check "push com memoria: diz pra onde vai" grep -qF "o lugar dela e o capybara-memory" <<<"$OUT"
    git -C "$R" rm -rq backups
    git -C "$R" commit -qm "tira a memoria"
    empurra main
    check "memoria no meio do historico: recusado" test "$EC" -ne 0
    empurra main:refs/heads/outra
    check "memoria em branch nova: recusado" test "$EC" -ne 0
    check "nada de memoria chegou no remoto" test "$(git -C "${BASE}/remoto.git" for-each-ref --format='%(objectname)')" = "$LIMPO"
    git -C "$R" reset -q --hard "$LIMPO"
    poe "docs/memory.md" "texto comum"
    git -C "$R" commit -qm nota
    empurra main main:refs/heads/temporaria
    check "push limpo depois disso: passa" test "$EC" -eq 0
    empurra --delete temporaria
    check "apagar branch: passa" test "$EC" -eq 0
fi

novo_repo
poe "apagado.txt" "AKIA$(rep H 16)"
rm -f "${R}/apagado.txt"
roda
check "staged mas apagado da arvore: sai com 1" test "$EC" -eq 1

novo_repo
printf 'PNG\0\0\0id=AKIA%s\0fim\n' "$(rep J 16)" > "${R}/img.bin"
git -C "$R" add -- img.bin
roda
check "binario com NUL: sai com 1" test "$EC" -eq 1
check "binario com NUL: cita AWS_KEY_ID" grep -qF "BLOQUEADO: AWS_KEY_ID detectado em img.bin" <<<"$OUT"

novo_repo
poe "limpo.md" "nada aqui"
poe "segredo.md" "ghp_$(rep U 36)"
poe "outro.md" "tambem limpo"
roda
check "so o arquivo com segredo aparece" test "$(grep -c '^BLOQUEADO' <<<"$OUT")" -eq 1
check "conta 1 violacao" grep -qF "pre-commit: 1 violacao" <<<"$OUT"

SHIM="${BASE}/shim"
CONTA="${BASE}/conta"
mkdir -p "$SHIM"
for cmd in git grep head sed tr cat xargs sort; do
    real="$(command -v "$cmd" || true)"
    [[ -z "$real" ]] && continue
    printf '#!/usr/bin/env bash\necho %s >> "%s"\nexec "%s" "$@"\n' "$cmd" "$CONTA" "$real" > "${SHIM}/${cmd}"
    chmod +x "${SHIM}/${cmd}"
done
novo_repo
for i in $(seq 1 50); do
    printf 'memoria %s\nsem segredo nenhum\n' "$i" > "${R}/m${i}.md"
done
git -C "$R" add -- .
: > "$CONTA"
INICIO=$SECONDS
OUT="$(cd "$R" && PATH="${SHIM}:${PATH}" bash "$HOOK" 2>&1)"
EC=$?
DUROU=$((SECONDS - INICIO))
PROCS="$(wc -l < "$CONTA" | tr -d ' ')"
echo "[test-pre-commit] 50 arquivos: ${PROCS} processos externos, ~${DUROU}s"
check "50 arquivos limpos: sai com 0" test "$EC" -eq 0
check "50 arquivos limpos: no maximo 10 processos externos (veio ${PROCS})" test "$PROCS" -le 10

echo ""
echo "==== test-pre-commit ===="
echo "passed: $PASSED"
echo "failed: $FAILED"
[[ "$FAILED" -eq 0 ]]
