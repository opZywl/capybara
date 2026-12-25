# commands/ — Comandos de barra do Capybara

Cada arquivo `.md` desta pasta vira um comando de barra no Claude Code.

## Fluxo de trabalho

| Comando | O que faz | Skill por tras |
|---------|-----------|----------------|
| `/cap-start [descricao]` | Workflow completo do zero | `capybara-brainstorming`, `capybara-gitignore-hygiene`, `capybara-using-git-worktrees` e `capybara-writing-plans` |
| `/cap-fix [descricao]` | Debug sistematico (4 fases root cause) | `capybara-systematic-debugging` |
| `/cap-review [escopo]` | Code review do diff em effort high | `capybara-requesting-code-review` |
| `/cap-finish` | Fechamento de branch (testes + merge/PR/keep/discard) | `capybara-finishing-a-development-branch` |
| `/cap-gitignore [escopo]` | Audita/corrige `.gitignore` antes de setup, build ou commit | `capybara-gitignore-hygiene` |

## Memorias

| Comando | O que faz |
|---------|-----------|
| `/cap-sync` | Roda `sync.cmd` (memory → capybara-memory → push). Nao envia nada se as memorias estiverem desligadas neste PC |
| `/cap-chats` | Mostra, guarda e traz de volta as conversas `.jsonl` dos projetos escolhidos |

## Contas e repositorio

Os `/capybara-*` chamam o `cswap`, o gerenciador de contas: `/capybara-list`, `/capybara-switch`, `/capybara-add` e os demais. O `/capybara-pull` atualiza o projeto em que voce esta. `/capybara-help` lista tudo.

## Suas regras

Os comandos nao carregam regra de ninguem. Eles seguem o seu `CLAUDE.md` e o do projeto: branch de origem, formato do commit, autor, idioma. Escreva la o que vale para voce, e todos passam a respeitar.

## Como instalar

- **Como plugin**: ja vem junto via `/plugin install capybara@opzywl`.
- **Global**: `skills.cmd install` copia tudo pra `~/.claude/commands/`.

## Criar mais comandos

Padrao do arquivo:

```markdown
---
name: cap-novo
description: Atalho capybara — descricao curta. Use quando ...
---

# /cap-novo — Titulo

Instrucao direta ao agente do que fazer (sem rodeios). Invoque skill X, faca Y, espere Z.

**Regras:** (lista enxuta)

Argumento: `$ARGUMENTS` — descricao do que esperar.
```

Depois rode `skills.cmd install`.
