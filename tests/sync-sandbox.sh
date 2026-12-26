#!/usr/bin/env bash
# sync-sandbox.sh - capybara + capybara-memory de mentira (origin bare + HOME falsa) pros testes dos .sh
# Nao e suite: os testes fazem source. SYNC_SH=<caminho> testa outra copia do sync.sh

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYNC_SRC="${SYNC_SH:-${REPO_ROOT}/sync.sh}"
BASE="$(mktemp -d "${TMPDIR:-/tmp}/capybara-sbx.XXXXXX")"
trap 'rm -rf "$BASE"' EXIT

PASSED=0
FAILED=0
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

usa_pc() {
    local pasta="$BASE"
    [[ "$1" == "1" ]] || pasta="${BASE}/pc$1"
    RAIZ="${pasta}/capybara"
    MEM="${pasta}/capybara-memory"
    FHOME="${pasta}/home"
    LOGS="${RAIZ}/logs"
}

real() { (cd "$1" && { pwd -W 2>/dev/null || pwd -P; }); }

usa_pc 1
ORIGIN="${BASE}/capybara-memory.git"
BIN="${BASE}/bin"
TRAVA="${LOGS}/sync.lock.d"
PENDENTE="${LOGS}/sync.pending"
GIT_REAL="$(command -v git)"
export GIT_CONFIG_GLOBAL="${BASE}/gitconfig"
printf '[user]\n\tname = Teste\n\temail = teste@example.invalid\n' > "$GIT_CONFIG_GLOBAL"

mkdir -p "$RAIZ" "$FHOME/.claude/projects/c--fake-proj/memory" "$BIN" "$LOGS"
cp "$SYNC_SRC" "$RAIZ/sync.sh"
cp "$REPO_ROOT/lib-paths.sh" "$RAIZ/lib-paths.sh"
printf -- '- [a](a.md)\n' > "$FHOME/.claude/projects/c--fake-proj/memory/MEMORY.md"
printf 'memoria a\n' > "$FHOME/.claude/projects/c--fake-proj/memory/a.md"
git -c init.defaultBranch=main init -q --bare "$ORIGIN"
git -c init.defaultBranch=main init -q "$MEM"
printf 'memorias\n' > "$MEM/README.md"
git -C "$MEM" add -- README.md 2>/dev/null
git -C "$MEM" commit -q -m inicial
git -C "$MEM" remote add origin "$ORIGIN"
git -C "$MEM" push -q -u origin main 2>/dev/null

cat > "$BIN/git" <<EOF
#!/usr/bin/env bash
if [[ ! -f "$BIN/disparou" ]]; then
    : > "$BIN/disparou"
    [[ -n "\${SBX_PENDENTE:-}" ]] && : > "\$SBX_PENDENTE"
fi
echo "\$*" >> "$BIN/chamadas.txt"
exec "$GIT_REAL" "\$@"
EOF
chmod +x "$BIN/git"

roda_script() {
    rm -f "$BIN/chamadas.txt" "$BIN/disparou"
    OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" bash "$RAIZ/$1" "${@:2}" 2>&1)"
    EC=$?
}

roda() { roda_script sync.sh "$@"; }
chamadas() { if [[ -f "$BIN/chamadas.txt" ]]; then wc -l < "$BIN/chamadas.txt" | tr -d ' '; else echo 0; fi; }
no_origin() { git -C "$ORIGIN" show "main:$1" 2>/dev/null; }
commits() { git -C "$ORIGIN" rev-list --count main; }

sem_rede() { git -C "$MEM" config remote.origin.pushurl "${BASE}/sem-rede.git"; }
com_rede() { git -C "$MEM" config --unset remote.origin.pushurl; }

outro_pc_muda() {
    [[ -d "${BASE}/outro" ]] || git clone -q "$ORIGIN" "${BASE}/outro" 2>/dev/null
    git -C "${BASE}/outro" pull -q --rebase origin main 2>/dev/null
    printf '%s\n' "$1" > "${BASE}/outro/backups/global/CLAUDE.md"
    git -C "${BASE}/outro" commit -q -m outro -- backups
    git -C "${BASE}/outro" push -q origin main 2>/dev/null
}

# Outro PC com o mesmo capybara e a mesma copia, e os projetos em $1
cria_pc2() {
    local de="$RAIZ"
    usa_pc 2
    mkdir -p "$LOGS" "$FHOME/.claude" "$1"
    cp "$de"/*.sh "$RAIZ/"
    if [[ -d "$de/.git" ]]; then git -c init.defaultBranch=main init -q "$RAIZ"; fi
    printf '{"scan_roots": ["%s"], "extra_projects": {}}\n' "$(real "$1")" > "$RAIZ/sources.json"
    git clone -q "$ORIGIN" "$MEM" 2>/dev/null
}

fim_da_suite() {
    echo ""
    echo "==== $1 ===="
    echo "passed: $PASSED"
    echo "failed: $FAILED"
    [[ "$FAILED" -eq 0 ]]
}
