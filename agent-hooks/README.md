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
  → ${CAPYBARA_PLUGIN_ROOT}/agent-hooks/run-hook.cmd session-start
  → bash agent-hooks/session-start
  → JSON com using-capybara escapado → injetado no contexto inicial do agente
```

A skill `capybara-using-capybara` ensina o agente a invocar as outras skills do capybara via tool `Skill` ou slash command.

### SessionEnd (auto-sync de memoria)

```
fim de sessao (matcher .*) →
  → ${CAPYBARA_PLUGIN_ROOT}/agent-hooks/run-hook.cmd session-end
  → bash agent-hooks/session-end
  → fork em background: sync.cmd --background
  → memorias desligadas neste PC: para aqui
  → memorias ligadas: vira backup + commit + push no repo capybara-memory
```

Async — nao bloqueia o fechamento. Logs em `logs/session-end.log` (gitignored, per-maquina). Se push falhar (conflito remoto), commit local fica retry automatico na proxima execucao.

Substitui o `install-hook.cmd` legado (que so cuidava do SessionEnd via `~/.claude/settings.json`). Esse novo hook eh per-plugin, ativa quando o plugin capybara estiver instalado.

## Como ativar

Tres caminhos:

1. **Plugin** (recomendado): `/plugin marketplace add opZywl/capybara` + `/plugin install capybara@opzywl`. Os hooks deste diretorio sao registrados automaticamente.
2. **Projeto-local sem plugin**: rodar Claude Code de dentro da pasta do capybara e ele descobre os manifests.
3. **Global por usuario**: `skills.cmd install` (ou copia manual de `session-start`/`run-hook.cmd`/`hooks.json` pra `~/.claude/hooks/`).

## Sem hook? Skills ainda funcionam

O hook eh **conveniencia** — sem ele, voce invoca skills via:

- Tool `Skill`: `Skill(skill="capybara-brainstorming")`
- Slash command: `/capybara-brainstorming`
- Pedido textual: `"usa a skill capybara-systematic-debugging"`

## Variavel CAPYBARA_PLUGIN_ROOT

Os manifests usam `${CAPYBARA_PLUGIN_ROOT}` (nao `${CLAUDE_PLUGIN_ROOT}`) pra evitar colisao quando o user roda multiplos plugins. O valor eh definido pelo plugin runtime; fallback automatico se ausente.

## Pra que serve a separacao hooks/ vs agent-hooks/

| Pasta | Tipo | Quando dispara |
|-------|------|----------------|
| [`hooks/`](../hooks/) | Git hook | `git commit` → `pre-commit` checa secrets antes de aceitar |
| [`agent-hooks/`](.) | Claude/Cursor hook | Inicio de sessao do agente → injeta contexto inicial |

Sao mundos diferentes. Mesma palavra ("hook") em contextos diferentes. Por isso pastas separadas.
