#!/usr/bin/env bash
# test-doctor.sh - Valida o diagnostico ponta a ponta do Capybara

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash "${REPO_ROOT}/doctor.sh" --ci

echo "[test-doctor] OK"
