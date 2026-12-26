#!/usr/bin/env bash
# test-encoding.sh - Testes do encoder em lib-paths.sh

set -uo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$TESTS_DIR")"
. "${REPO_ROOT}/lib-paths.sh"

PASSED=0
FAILED=0
FAILURES=()

assert_eq() {
    local actual="$1"
    local expected="$2"
    local name="$3"
    if [[ "$actual" == "$expected" ]]; then
        PASSED=$((PASSED + 1))
    else
        FAILED=$((FAILED + 1))
        FAILURES+=("FAIL: $name\n  expected: $expected\n  got:      $actual")
    fi
}

assert_eq "$(encode_name 'C:\Users\ana\projetos\capybara')" "c--Users-ana-projetos-capybara" "encode capybara"
assert_eq "$(encode_name 'C:\Users\ana\projetos\site.web')" "c--Users-ana-projetos-site-web" "encode com dot"
assert_eq "$(encode_name 'C:\Users\ana\projetos\minha_api')" "c--Users-ana-projetos-minha-api" "encode com underscore"
assert_eq "$(encode_name 'C:\Users\ana\projetos\Lista-Compras')" "c--Users-ana-projetos-Lista-Compras" "encode com dash preserva"
assert_eq "$(encode_name 'D:\dev\projeto-novo')" "d--dev-projeto-novo" "encode drive D"
assert_eq "$(NO_WINDOWS=1; encode_name '/c/Users/ana/projetos/capybara')" "c--Users-ana-projetos-capybara" "encode do caminho no Git Bash"
assert_eq "$(NO_WINDOWS=; encode_name '/c/Users/ana/projetos/capybara')" "-c-Users-ana-projetos-capybara" "no Linux, /c e uma pasta como outra"
assert_eq "$(NO_WINDOWS=1; encode_name /d)" "d--" "encode da raiz do disco"

assert_eq "$(encode_name 'C:\Users\ana\Meus Projetos\a (novo)')" "c--Users-ana-Meus-Projetos-a--novo-" "encode com espaco e parenteses"
assert_eq "$(encode_name '/home/ana/projetos/site.web')" "-home-ana-projetos-site-web" "encode caminho do Linux"
assert_eq "$(encode_name 'C:\Users\ana\Café')" "c--Users-ana-Caf-" "encode com acento"
assert_eq "$(LC_ALL=C bash -c '. "$1"; encode_name "/home/ana/Café"' _ "${REPO_ROOT}/lib-paths.sh")" "-home-ana-Caf-" "encode com acento fora do UTF-8"

BASE="$(mktemp -d)"
trap 'rm -rf "$BASE"' EXIT
for nome in minha_api site.web Lista-Compras 'Meu Projeto' 'Café' 'a - b' .oculta site site/web-antigo; do
    mkdir -p "$BASE/$nome"
    acha_pelo_codigo "$BASE" "$(codifica_nome "$nome")" || ACHADO=""
    assert_eq "$ACHADO" "$BASE/$nome" "decode $nome"
done
acha_pelo_codigo "$BASE" nao-existe && ACHADO=achou || ACHADO=""
assert_eq "$ACHADO" "" "decode de pasta que nao existe"

echo
echo "==== test-encoding (bash) ===="
echo "passed: $PASSED"
echo "failed: $FAILED"
if [[ "$FAILED" -gt 0 ]]; then
    echo
    printf '%b\n' "${FAILURES[@]}"
    exit 1
fi
exit 0
