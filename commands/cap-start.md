---
name: cap-start
description: Atalho capybara — abre brainstorm + plan + worktree em sequencia. Use quando comecar uma feature/refator do zero.
---

# /cap-start — Workflow completo do zero

Voce vai conduzir um workflow completo de inicio de feature usando as skills do capybara, NA ORDEM:

1. **Invoque `capybara-brainstorming`** primeiro (Skill tool). Refine a ideia ate ter um spec aprovado pelo usuario.
2. **Invoque `capybara-gitignore-hygiene`** antes de setup/build pra garantir `.gitignore` correto para o stack.
3. **Invoque `capybara-using-git-worktrees`** em seguida pra criar branch dedicada com worktree isolada.
4. **Invoque `capybara-writing-plans`** pra quebrar o spec em tasks de 2-5 min.
5. Pergunte ao usuario se quer executar via `capybara-subagent-driven-development` (autonomo, com two-stage review) ou `capybara-executing-plans` (batches com checkpoint humano).

**Regras (valem mais que o default das skills):**
- Responda no idioma em que o usuario escreve.
- O `CLAUDE.md` do projeto e o do usuario vem primeiro: branch de origem, autor e formato do commit. Sem regra escrita, siga o que o historico do git ja usa.
- Nunca `git add -A`: stage por caminho.
- `.gitignore` precisa estar certo antes de instalar deps, rodar build ou commitar.

Argumento opcional: `$ARGUMENTS` — descricao curta do que quer construir. Se vier vazio, peca ao usuario.
