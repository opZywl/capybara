# agent-hooks/ — Hooks de agente (Claude Code / Cursor)

Pasta dedicada a **hooks consumidos pelo agente** (Claude Code, Cursor). Separada de [`hooks/`](../hooks/) (que abriga os **git hooks** do repo, tipo `pre-commit`) pra evitar conflito de nomes.

## Conteudo

| Arquivo | Quem consome | Para que serve |
|---------|--------------|----------------|
| `hooks.json` | Claude Code | Manifesto de `SessionStart` (startup\|clear\|compact) + `SessionEnd` (.*) → `run-hook.cmd session-start` / `session-end` |
| `hooks-cursor.json` | Cursor | Mesmo eventos, formato `sessionStart` / `sessionEnd` |
| `run-hook.cmd` | Windows | Polyglot launcher: descobre Git Bash em paths conhecidos (`C:\Program Files\Git\bin\bash.exe`, etc.) e executa o hook bash. Fallback silencioso se nao achar (plugin continua funcionando sem auto-injection). |
| `session-start` | Bash | Le `skills/capybara-using-capybara/SKILL.md`, escapa pra JSON, e emite o formato esperado por cada harness (`additionalContext` pra Claude Code, `additional_context` pra Cursor, `additionalContext` top-level pra Copilot CLI) |
| `session-end` | Bash | Roda `sync.cmd --background` no fim da sessao pra espelhar memoria criada → capybara-memory → push GitHub. Com as memorias desligadas neste PC, o `sync.cmd` sai sem enviar nada. Async, nao bloqueia o fechamento. Logs em `logs/session-end.log` (gitignored). |

## Como dispara

### SessionStart (injecao de contexto)

```
inicio de sessao → matcher (startup|clear|compact) bate
  → bash "${CLAUDE_PLUGIN_ROOT}/agent-hooks/run-hook.cmd" session-start
  → bash agent-hooks/session-start
  → JSON com using-capybara escapado → injetado no contexto inicial do agente
```

A skill `capybara-using-capybara` ensina o agente a invocar as outras skills do capybara via tool `Skill` ou slash command.

### SessionEnd (auto-sync de memoria)

```
fim de sessao (matcher .*) →
  → bash "${CLAUDE_PLUGIN_ROOT}/agent-hooks/run-hook.cmd" session-end
  → bash agent-hooks/session-end
  → fork em background: sync.cmd --background
  → memorias desligadas neste PC: para aqui
  → memorias ligadas: vira backup + commit + push no repo capybara-memory
```

Async — nao bloqueia o fechamento. Logs em `logs/session-end.log` (gitignored, per-maquina). Se push falhar (conflito remoto), commit local fica retry automatico na proxima execucao.

Quem usa a pasta do capybara, sem o plugin, tem o mesmo envio pelo `install-hook.cmd`, que grava o SessionEnd no `~/.claude/settings.json`.

## Como ativar

Tres caminhos:

1. **Plugin** (recomendado): `/plugin marketplace add opZywl/capybara` + `/plugin install capybara@opzywl`. Os hooks deste diretorio sao registrados automaticamente.
2. **So numa sessao, sem instalar**: `claude --plugin-dir <pasta do capybara>`.
3. **Global por usuario**: `skills.cmd install`, que grava o SessionStart no `~/.claude/settings.json`.

## Sem hook? Skills ainda funcionam

O hook eh **conveniencia** — sem ele, voce invoca skills via:

- Tool `Skill`: `Skill(skill="capybara-brainstorming")`
- Slash command: `/capybara-brainstorming`
- Pedido textual: `"usa a skill capybara-systematic-debugging"`

## Variavel CLAUDE_PLUGIN_ROOT

O `hooks.json` usa `${CLAUDE_PLUGIN_ROOT}`, a pasta onde o Claude Code instalou o plugin. Cada plugin recebe a sua, entao varios plugins convivem sem conflito. Quem aponta pro arquivo eh o campo `hooks` do `.claude-plugin/plugin.json`: sem ele o Claude Code so procura em `hooks/hooks.json`.

## Pra que serve a separacao hooks/ vs agent-hooks/

| Pasta | Tipo | Quando dispara |
|-------|------|----------------|
| [`hooks/`](../hooks/) | Git hook | `git commit` → `pre-commit` checa secrets antes de aceitar |
| [`agent-hooks/`](.) | Claude/Cursor hook | Inicio de sessao do agente → injeta contexto inicial |

Sao mundos diferentes. Mesma palavra ("hook") em contextos diferentes. Por isso pastas separadas.
