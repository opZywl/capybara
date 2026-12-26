#!/usr/bin/env bash
# skills.sh - Gerencia a biblioteca de skills Capybara (bash)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if command -v pwsh >/dev/null 2>&1; then
  exec pwsh -NoProfile -ExecutionPolicy Bypass -File "${REPO_ROOT}/skills.ps1" "$@"
fi

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "${REPO_ROOT}/skills.ps1")" "$@"
fi

cmd="${1:-status}"
case "$cmd" in
  status)
    echo "==== capybara skills status ===="
    echo "Repo: ${REPO_ROOT}"
    echo "Skills ativas: $(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' 2>/dev/null | wc -l | tr -d ' ')"
    echo "Vendor upstream: $([[ -d "${REPO_ROOT}/vendor/superpowers/skills" ]] && echo presente || echo ausente)"
    ;;
  list)
    for skill in "${REPO_ROOT}"/skills/capybara-*; do
      [[ -f "${skill}/SKILL.md" ]] || continue
      name="$(grep -m1 '^name:' "${skill}/SKILL.md" | sed 's/^name:[[:space:]]*//')"
      desc="$(grep -m1 '^description:' "${skill}/SKILL.md" | sed 's/^description:[[:space:]]*//; s/^"//; s/"$//')"
      printf "  %-42s %s\n" "$name" "$desc"
    done
    ;;
  verify)
    test -d "${REPO_ROOT}/vendor/superpowers/skills"
    test -f "${REPO_ROOT}/.codex-plugin/plugin.json"
    test -f "${REPO_ROOT}/agent-hooks/session-start"
    count="$(find "${REPO_ROOT}/skills" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' | wc -l | tr -d ' ')"
    [[ "$count" -ge 10 ]]
    echo "OK  verificacao basica passou (${count} skills)"
    ;;
  install)
    echo "No Linux e no macOS, as skills entram pelo plugin. Dentro do Claude Code, rode:"
    echo "  /plugin marketplace add opZywl/capybara"
    echo "  /plugin install capybara@opzywl"
    exit 1
    ;;
  uninstall)
    echo "No Linux e no macOS, as skills saem pelo plugin. Dentro do Claude Code, rode:"
    echo "  /plugin uninstall capybara@opzywl"
    exit 1
    ;;
  snapshots|rollback|sync-upstream)
    echo "ERRO: no Linux e no macOS, este comando precisa do PowerShell (pwsh)." >&2
    exit 1
    ;;
  *)
    echo "Uso: skills.sh [status|list|verify|install|uninstall|snapshots|rollback|sync-upstream]" >&2
    exit 2
    ;;
esac
