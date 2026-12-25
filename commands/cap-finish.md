---
name: cap-finish
description: Atalho capybara — fecha branch (verifica testes + merge/PR/keep/discard). Use quando todas as tasks da feature terminaram.
---

# /cap-finish — Fechamento de branch

Invoque `capybara-finishing-a-development-branch` (Skill tool). A skill vai:

1. Rodar a suite de testes do projeto e mostrar resultado
2. Verificar que nao ha `// TODO capybara`, `xfail`, `skip` introduzidos pelo trabalho
3. Apresentar 4 opcoes ao usuario: merge / abrir PR / manter branch / descartar
4. Aplicar a opcao escolhida (sem destruicao silenciosa)

**Regras (valem mais que o default da skill):**
- Responda no idioma em que o usuario escreve.
- O `CLAUDE.md` do projeto diz se o trabalho entra por PR ou por merge direto. Sem regra escrita, sugira abrir PR.
- Nunca faca push na branch principal sem o usuario pedir.
- Autor e formato do commit: os que o `CLAUDE.md` e o historico do git ja usam.
- Apos fechar branch dedicada, limpar worktree do `capybara-using-git-worktrees`.

Sem argumentos.
