#!/usr/bin/env bash
# help.sh - Lista todos os comandos com one-liner (bash)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

get_oneliner() {
    local f="$1"
    [[ ! -f "$f" ]] && return
    head -3 "$f" | grep -oE '^#\s*[A-Za-z._-]+\s+-\s+.+' | head -1 | sed 's/^#\s*[A-Za-z._-]\+\s\+-\s\+//' || echo ""
}

print_group() {
    local title="$1"
    shift
    echo "## $title"
    for sh in "$@"; do
        local full="${REPO_ROOT}/${sh}"
        [[ ! -f "$full" ]] && continue
        local desc="$(get_oneliner "$full")"
        printf "  %-22s %s\n" "$sh" "$desc"
    done
    echo
}

echo
echo "             .---."
echo "            (o   o)        capybara"
echo "           ( =^=  )        guardiao silencioso do Claude Code"
echo "          (        )       opZywl"
echo "          (         )=__"
echo "          (___)__)__)"
echo
echo "==== capybara - comandos disponiveis ===="
echo "Repo: $REPO_ROOT"
echo

print_group "Setup / Bootstrap" bootstrap.sh setup.sh install-hook.sh uninstall-hook.sh
print_group "Memorias" memoria.sh sync.sh
print_group "Atualizar" update.sh
print_group "Inspecao" status.sh discover.sh search-memory.sh memory-diff.sh health.sh
print_group "Diagnostico" doctor.sh
print_group "Restore / Snapshot" restore.sh snapshot.sh
print_group "Config" add-project.sh
print_group "Skills Capybara" skills.sh
print_group "Contas Claude" renew.sh
print_group "Meta" help.sh

echo "## Flags comuns"
echo "  memoria.sh ligar          este PC passa a enviar memorias pro capybara-memory"
echo "  memoria.sh desligar       este PC para de enviar"
echo "  sync.sh --dry-run         mostra o que faria sem mudar"
echo "  sync.sh --pull-first      git pull --rebase antes"
echo "  sync.sh --check-only      exit 1 se drift"
echo "  sync.sh --background      silencioso"
echo "  restore.sh --list/--all"
echo "  search-memory.sh --backup/--regex/--case"
echo "  health.sh --days 30"
echo "  snapshot.sh --force"
echo "  bootstrap.sh --no-hook"
echo "  update.sh --force-clean"
echo "  discover.sh --deep|--ultra-deep"
echo "  add-project.sh <path> --root|--watch|--no-sync"
echo "  skills.sh status|list|verify"
echo "  skills.cmd install|sync-upstream  # Windows/PowerShell completo"
echo "  skills.cmd snapshots|rollback"
echo "  doctor.sh --ci"
echo

echo "Doc completa: SETUP.md  |  Overview projetos: CLAUDE.md  |  Front-page: README.md"
echo
