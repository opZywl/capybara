# agents/ — Seus agentes

Um agente e um perfil com o contexto e as regras de um projeto. O Claude Code chama ele sozinho quando a tarefa combina com a descricao, ou quando voce pede.

Esta pasta vem vazia de proposito: agente bom conhece o **seu** projeto. Ponha aqui um arquivo `.md` por agente e rode `skills.cmd install`, que copia todos pra `~/.claude/agents/`.

## Modelo

```markdown
---
name: minha-loja
description: Especialista na loja virtual (Next.js e Postgres). Use quando a tarefa tocar o repo minha-loja.
tools: Bash, Read, Edit, Write, Glob, Grep
---

# Stack
Next.js com app router, Postgres com Drizzle, testes com Vitest.

# Regras
1. Branch sempre sai de `main` e entra por PR.
2. Migracao de banco so com autorizacao.
3. Preco e estoque nunca vem do cliente: conferir no servidor.

# Como trabalhar
1. Defeito: comece por `capybara-systematic-debugging`.
2. Funcao nova: comece por `capybara-brainstorming`.
3. Antes de dizer que terminou: `capybara-verification-before-completion`.
```

## O que faz um agente funcionar

- **Descricao concreta.** E por ela que o Claude decide chamar. Diga o projeto e quando usar.
- **Regra que muda decisao.** "Escreva codigo limpo" nao ajuda. "Nunca edite `src/gerado/`" ajuda.
- **Sem segredo.** Senha, token e endereco interno ficam fora do arquivo.
