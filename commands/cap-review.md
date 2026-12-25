---
name: cap-review
description: Atalho capybara — code review do diff atual em effort high. Use entre tasks ou antes de abrir PR.
---

# /cap-review — Code review do branch

Invoque `capybara-requesting-code-review` (Skill tool).

Apos o reviewer reportar findings:
1. Mostre os findings agrupados por severidade (critical → major → minor → nit)
2. Para cada critical/major: explique a causa raiz e proponha fix concreto (path:linha)
3. Espere autorizacao do usuario antes de aplicar fixes — NAO aplique unilateralmente

**Regras:**
- Responda no idioma em que o usuario escreve.
- Critical bloqueia merge (mesmo se a feature "funciona"). Major precisa decisao explicita do usuario.
- Citar paths com markdown `[file.ts:42](path/file.ts#L42)`.
- Quem faz o merge eh o usuario, a nao ser que ele peca.
- Nunca `git add -A`: stage por caminho.

Argumento opcional: `$ARGUMENTS` — escopo (ex: "frontend", "backend", "so o ultimo commit"). Default: diff completo do branch atual contra a branch principal do repo (a que `git symbolic-ref refs/remotes/origin/HEAD` mostra).
