#!/usr/bin/env bash
# test-skills.sh - Valida biblioteca de skills Capybara

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash "${REPO_ROOT}/skills.sh" verify

count="$(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' | wc -l | tr -d ' ')"
unexpected="$(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d ! -name 'capybara-*' -print -quit)"
if [[ -n "$unexpected" ]]; then
  echo "[test-skills] ERRO: diretorio inesperado em skills/: ${unexpected}" >&2
  exit 1
fi
if [[ "$count" -lt 10 ]]; then
  echo "[test-skills] ERRO: poucas skills: ${count}" >&2
  exit 1
fi

while IFS= read -r -d '' skill_dir; do
  name="$(basename "$skill_dir")"
  skill_file="${skill_dir}/SKILL.md"
  grep -q "^name:[[:space:]]*${name}[[:space:]]*$" "$skill_file"
done < <(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' -print0)

if grep -RInE 'Superpowers|superpowers|obra/superpowers|Jesse Vincent|Prime Radiant' "${REPO_ROOT}/skills" >/tmp/capybara-skill-branding.txt 2>/dev/null; then
  cat /tmp/capybara-skill-branding.txt >&2
  exit 1
fi

echo "[test-skills] OK"
