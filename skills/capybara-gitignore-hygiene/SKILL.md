---
name: capybara-gitignore-hygiene
description: Use before creating, scaffolding, setting up, building, or committing any project to audit .gitignore and keep dependencies, generated outputs, caches, temp files, secrets, uploads, and local machine files out of git.
---

# Gitignore hygiene

Use this skill whenever you create a project, run setup/install/build commands, prepare a commit, or see suspicious untracked files. The goal is simple: every project gets a `.gitignore` that matches its stack before generated files can leak into git.

## Non-negotiables

- Inspect the project before changing `.gitignore`: look for `package.json`, lockfiles, `pyproject.toml`, `requirements.txt`, `Cargo.toml`, `go.mod`, `composer.json`, Gradle/Maven files, Docker files, mobile folders, and framework config.
- Read the existing `.gitignore` first. Preserve intentional comments and local conventions.
- Add the ignore rules before running commands that create junk (`npm install`, `pnpm install`, `next build`, tests with coverage, Docker volumes, Python env creation, etc.).
- Never use `git add -A`. Stage explicit paths only.
- Treat `.env`, uploads, patient/customer files, logs, databases, local caches, and generated artifacts as blocked unless the user explicitly says otherwise.
- If something generated is already tracked, stop and call it out. Do not remove tracked files silently.

## Audit flow

1. Identify the stack and generated folders this project can create.
2. Check current ignore coverage:
   - `git status --short --ignored`
   - `git check-ignore -v <suspicious-path>` when a path looks generated
   - `git ls-files` filtered for common junk paths
3. Update `.gitignore` with only the rules this repo needs, plus universal safety rules.
4. Re-run `git status --short --ignored` and confirm generated folders are ignored.
5. Before commit, run a tracked-junk scan and show the result in the final verification.

## Universal block

Every normal repo should ignore these unless there is a documented reason not to:

```gitignore
# dependencies
node_modules/
.pnp.*

# env/secrets
.env
.env.*
!.env.example

# logs
logs/
*.log
npm-debug.log*
yarn-debug.log*
yarn-error.log*
pnpm-debug.log*

# local/temp/cache
tmp/
temp/
.cache/
.local/
.capybara/

# user/generated uploads
uploads/
storage/
public/uploads/

# coverage/build output
coverage/
.turbo/
.next/
dist/
build/
out/

# OS/editor
.DS_Store
Thumbs.db
.idea/
.vscode/
*.swp
*.swo
```

## Stack-specific additions

Use `templates.md` in this skill folder for ready blocks:

- Node/Next/Vite/Turborepo
- Python
- Rust/Tauri
- Go
- Java/Gradle/Maven
- PHP/Composer
- Docker/local infrastructure
- Mobile desktop outputs

## Intentional exceptions

Some repos intentionally track folders that often look suspicious, such as audited vendored source, fixtures, generated examples, or plugin packages. If keeping one is correct:

- Document why in `.gitignore`, README, or the task summary.
- Keep the exception narrow, for example `!vendor/audited-source/` instead of allowing all `vendor/`.
- Run `git ls-files <path>` to understand exactly what is tracked.

## Final verification

Before saying the work is done, verify:

```powershell
git status --short
git ls-files | rg '(^|/)(node_modules|\.next|coverage|\.turbo|\.cache|tmp|temp|uploads)(/|$)|(^|/)\.env($|[./])'
```

If `rg` is unavailable, use the platform grep/find equivalent. Any hit in the second command needs explanation or cleanup before commit.
