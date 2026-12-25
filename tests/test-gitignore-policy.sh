#!/usr/bin/env bash
# test-gitignore-policy.sh - Valida memoria/politica de .gitignore do Capybara

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL_ROOT="${REPO_ROOT}/skills/capybara-gitignore-hygiene"

echo "[test-gitignore-policy] skill ativa"
[[ -f "${SKILL_ROOT}/SKILL.md" ]] || { echo "ERRO: ausente ${SKILL_ROOT}/SKILL.md" >&2; exit 1; }
[[ -f "${SKILL_ROOT}/templates.md" ]] || { echo "ERRO: ausente ${SKILL_ROOT}/templates.md" >&2; exit 1; }

combined="$(cat "${SKILL_ROOT}/SKILL.md" "${SKILL_ROOT}/templates.md")"
for needle in \
  "name: capybara-gitignore-hygiene" \
  "node_modules/" \
  ".env" \
  ".next/" \
  "coverage/" \
  "tmp/" \
  "uploads/" \
  "git add -A"; do
  grep -Fq "$needle" <<<"$combined" || { echo "ERRO: regra obrigatoria ausente: $needle" >&2; exit 1; }
done

echo "[test-gitignore-policy] .gitignore do repo"
for needle in "node_modules/" ".env" ".next/" "coverage/" "tmp/" "uploads/" "/backups/"; do
  grep -Fq "$needle" "${REPO_ROOT}/.gitignore" || { echo "ERRO: .gitignore nao cobre $needle" >&2; exit 1; }
done

echo "[test-gitignore-policy] OK"
