#!/usr/bin/env bash
# run-all.sh - Roda os testes bash

set -uo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TESTS=(
    "test-encoding.sh"
    "test-skills.sh"
    "test-hooks.sh"
    "test-gitignore-policy.sh"
    "test-permissions.sh"
    "test-doctor.sh"
    "test-pre-commit.sh"
    "test-project-name.sh"
    "test-sync-sh.sh"
    "test-sync-dois-pcs.sh"
    "test-dois-pcs-conteudo.sh"
    "test-dois-pcs-casos.sh"
    "test-nomes-iguais.sh"
    "test-memoria-sh.sh"
    "test-update.sh"
    "test-instalador.sh"
    "test-renew.sh"
)

TOTAL=0
FAILED=0
for t in "${TESTS[@]}"; do
    p="${TESTS_DIR}/${t}"
    [[ ! -f "$p" ]] && { echo "(skip $t - nao existe)"; continue; }
    echo
    echo ">>> Rodando $t"
    bash "$p"
    rc=$?
    TOTAL=$((TOTAL + 1))
    [[ "$rc" -ne 0 ]] && FAILED=$((FAILED + 1))
done

echo
echo "==== TOTAL ===="
echo "Suites rodados: $TOTAL"
echo "Suites com falha: $FAILED"
exit "$FAILED"
