# docs/skills/ — Documentacao das skills do Capybara

Documentacao de apoio das skills de [skills/](../../skills/) e dos hooks de [agent-hooks/](../../agent-hooks/). As skills seguem em ingles: o texto delas foi ajustado em testes de comportamento de agente, e traduzir muda o resultado.

## Quando cada skill dispara

| Skill | Quando entra em acao |
|-------|----------------------|
| `capybara-using-capybara` | Toda vez que uma conversa comeca — eh o bootstrap que ensina o agente a usar as outras skills |
| `capybara-brainstorming` | Antes de qualquer coisa criativa (nova feature, componente, refator) — faz perguntas socraticas e produz spec |
| `capybara-gitignore-hygiene` | Antes de criar projeto, setup, install, build ou commit — garante `.gitignore` certo e bloqueia lixo gerado/secrets |
| `capybara-writing-plans` | Apos brainstorm aprovado — quebra em tasks de 2-5 min com paths, codigo e verificacao |
| `capybara-using-git-worktrees` | Antes de implementar um plano — cria worktree isolada em branch dedicada |
| `capybara-subagent-driven-development` | Durante implementacao — dispatcheia um subagent por task com two-stage review |
| `capybara-executing-plans` | Alternativa ao subagent — executa em batches com checkpoints humanos |
| `capybara-dispatching-parallel-agents` | Quando varias tasks sao independentes — roda subagents em paralelo |
| `capybara-test-driven-development` | Sempre que escrever codigo de feature — enforce RED/GREEN/REFACTOR |
| `capybara-systematic-debugging` | Quando algo nao funciona — 4 fases de root cause (nao tentativa-e-erro) |
| `capybara-verification-before-completion` | Antes de marcar uma task como pronta — checklist obrigatorio |
| `capybara-requesting-code-review` | Entre tasks — pre-review checklist + dispatch do reviewer |
| `capybara-receiving-code-review` | Apos receber feedback — como responder/priorizar |
| `capybara-finishing-a-development-branch` | Quando tudo termina — verifica testes, oferece merge/PR/keep/discard |
| `capybara-writing-skills` | Quando voce quer criar uma skill nova ou editar existente |

## Como invocar manualmente

Mesmo sem o hook SessionStart ativo, da pra forcar uma skill via:

```
/capybara-brainstorming
/capybara-gitignore-hygiene
/capybara-writing-plans
/capybara-using-git-worktrees
```

Ou perguntar diretamente: _"usa a skill `capybara-systematic-debugging` pra resolver isso"_.

## Como instalar

Dois caminhos. Escolha um so, pra nao carregar tudo em dobro:

1. **Plugin**, de dentro do Claude Code:
   ```
   /plugin marketplace add opZywl/capybara
   /plugin install capybara@opzywl
   ```
2. **Global por usuario**: `skills.cmd install`, na pasta do capybara. Copia as skills, os agents e os comandos pra `~/.claude` e liga o hook SessionStart.

## Outros documentos

- [windows/](windows/) — `polyglot-hooks.md` explica como `run-hook.cmd` aciona Git Bash no Windows
- [testing.md](testing.md) — como as proprias skills sao testadas
- [opencode-setup.md](opencode-setup.md) — guia de instalacao no OpenCode (alternativa ao Claude Code)

## Conflitos e prioridade

O `capybara-using-capybara/SKILL.md` deixa claro:

1. **Instrucoes do usuario** (CLAUDE.md, GEMINI.md, AGENTS.md, mensagem direta) tem prioridade absoluta
2. Skills do capybara sobrescrevem comportamento default quando conflitam
3. System prompt default fica em terceiro

Se o seu `CLAUDE.md` diz pra responder em portugues e a skill esta em ingles, vence o seu `CLAUDE.md`. Vale o mesmo pro formato e pro autor dos commits.

## Atalhos

Os comandos `/cap-*` juntam skills que costumam andar juntas. A lista esta em [commands/README.md](../../commands/README.md).

## Detalhes desta biblioteca

- **Prefixo `capybara-`** em todos os nomes: evita colisao com skills de outros plugins instalados
- **Variavel `CAPYBARA_PLUGIN_ROOT`**, com fallback automatico para `CLAUDE_PLUGIN_ROOT`
- **Marketplace `opzywl`**
- **Licenca**: os textos originais e o aviso MIT deles ficam em [vendor/superpowers/](../../vendor/superpowers/)
