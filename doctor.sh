#!/usr/bin/env bash
# doctor.sh - Diagnostico basico do Capybara para bash/CI

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_ROOT"
ERRORS=0
WARNINGS=0
OKS=0

ok() { OKS=$((OKS + 1)); echo "OK  $*"; }
warn() { WARNINGS=$((WARNINGS + 1)); echo "AVISO  $*"; }
err() { ERRORS=$((ERRORS + 1)); echo "ERRO  $*" >&2; }

need_file() {
  [[ -f "${REPO_ROOT}/$1" ]] && ok "$1 presente" || err "$1 ausente"
}

json_ok() {
  python -m json.tool "${REPO_ROOT}/$1" >/dev/null && ok "$1 JSON valido" || err "$1 JSON invalido"
}

skill_tree_ok() {
  local dir="$1"
  local root="${REPO_ROOT}/${dir}"
  if [[ ! -d "$root" ]]; then
    err "$dir ausente"
    return
  fi
  local unexpected
  unexpected="$(find "$root" -mindepth 1 -maxdepth 1 -type d ! -name 'capybara-*' -print -quit)"
  [[ -z "$unexpected" ]] || err "$dir tem diretorio inesperado: $unexpected"
  local count
  count="$(find "$root" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' | wc -l | tr -d ' ')"
  [[ "$count" -ge 10 ]] && ok "$dir tem $count skills Capybara" || err "$dir tem poucas skills: $count"
  while IFS= read -r -d '' skill_dir; do
    local name
    name="$(basename "$skill_dir")"
    grep -q "^name:[[:space:]]*${name}[[:space:]]*$" "${skill_dir}/SKILL.md" || err "$dir/$name com frontmatter divergente"
  done < <(find "$root" -mindepth 1 -maxdepth 1 -type d -name 'capybara-*' -print0)
}

gitignore_hygiene_ok() {
  local bad
  if ! git ls-files >/tmp/capybara-doctor-tracked.txt 2>/dev/null; then
    warn "nao foi possivel auditar arquivos rastreados pelo git"
    return
  fi
  bad="$(grep -E '(^|/)(node_modules|\.next|\.nuxt|\.output|\.vercel|\.turbo|coverage|playwright-report|test-results|\.cache|tmp|temp|\.local|\.capybara|uploads|storage)(/|$)|(^|/)public/uploads/|(^|/)\.env($|[./])' /tmp/capybara-doctor-tracked.txt | grep -Ev '(^|/)\.env\.example$' || true)"
  if [[ -n "$bad" ]]; then
    echo "$bad" | head -n 10 >&2
    err "git rastreia arquivos/pastas que deveriam ser ignorados"
  else
    ok "git sem arquivos gerados/secrets comuns rastreados"
  fi
}

sem_memorias_ok() {
  local achados
  achados="$(git ls-files -- backups memory '*/memory/*' '*.jsonl' 2>/dev/null | head -5)"
  if [[ -n "$achados" ]]; then
    echo "$achados" >&2
    err "memoria rastreada neste repo (o lugar dela e o capybara-memory)"
  else
    ok "nenhuma memoria rastreada neste repo"
  fi
}

echo "==== capybara doctor ===="
echo "Repo: ${REPO_ROOT}"
echo

for f in README.md SETUP.md CLAUDE.md skills.ps1 lib-command-discovery.ps1 skills.cmd skills.sh doctor.ps1 doctor.cmd doctor.sh permissions.ps1 permissions.cmd permissions.sh memoria.ps1 memoria.cmd memoria.sh \
  commands/README.md commands/cap-start.md commands/cap-fix.md commands/cap-review.md commands/cap-finish.md commands/cap-gitignore.md agents/README.md \
  .opencode/plugins/capybara.js agent-hooks/run-hook.cmd agent-hooks/session-start hooks/pre-commit hooks/pre-commit-ci.sh; do
  need_file "$f"
done

for f in package.json .codex-plugin/plugin.json .claude-plugin/plugin.json .cursor-plugin/plugin.json gemini-extension.json .claude-plugin/marketplace.json; do
  json_ok "$f"
done

version="$(python - <<'PY'
import json, pathlib
root = pathlib.Path('.')
files = ['package.json','.codex-plugin/plugin.json','.claude-plugin/plugin.json','.cursor-plugin/plugin.json','gemini-extension.json']
versions = [json.load(open(root / f, encoding='utf-8'))['version'] for f in files]
print(versions[0] if len(set(versions)) == 1 else 'MISMATCH:' + ','.join(versions))
PY
)"
[[ "$version" != MISMATCH:* ]] && ok "versao alinhada: $version" || err "versoes divergentes: ${version#MISMATCH:}"

skill_tree_ok skills

for forbidden in hooks/hooks.json hooks/hooks-cursor.json hooks/run-hook.cmd hooks/session-start; do
  [[ ! -e "${REPO_ROOT}/${forbidden}" ]] || err "hook de agente duplicado em $forbidden"
done
ok "hooks/ reservado para git hooks"

if grep -RInE 'github\.com/obra/capybara|github\.com/obra/superpowers|using-superpowers|Jesse Vincent|Prime Radiant' \
  "${REPO_ROOT}/skills" "${REPO_ROOT}/docs" "${REPO_ROOT}/agent-hooks" \
  "${REPO_ROOT}/commands" "${REPO_ROOT}/agents" "${REPO_ROOT}/.opencode" "${REPO_ROOT}/.claude-plugin" "${REPO_ROOT}/.codex-plugin" "${REPO_ROOT}/.cursor-plugin" >/tmp/capybara-doctor-branding.txt 2>/dev/null; then
  cat /tmp/capybara-doctor-branding.txt >&2
  err "arquivos ativos contem branding legado"
else
  ok "arquivos ativos sem branding legado"
fi

gitignore_hygiene_ok
sem_memorias_ok

[[ -f "${REPO_ROOT}/vendor/superpowers/package.json" ]] && ok "vendor/superpowers presente" || err "vendor/superpowers/package.json ausente"

if command -v node >/dev/null 2>&1; then
  node --check "${REPO_ROOT}/.opencode/plugins/capybara.js" >/dev/null && ok "OpenCode plugin passa node --check" || err "OpenCode plugin com erro de sintaxe"
else
  warn "node nao encontrado no PATH"
fi

echo
echo "Resumo: OK=${OKS}  Avisos=${WARNINGS}  Erros=${ERRORS}"
[[ "$ERRORS" -eq 0 ]]
