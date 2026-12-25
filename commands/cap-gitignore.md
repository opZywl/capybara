---
name: cap-gitignore
description: Atalho capybara - audita e corrige .gitignore antes de setup, build ou commit. Use quando criar projeto, instalar deps, gerar build ou ver arquivos untracked suspeitos.
---

# /cap-gitignore - Higiene de gitignore

Invoque `capybara-gitignore-hygiene` e faca uma auditoria completa do projeto atual.

Passos obrigatorios:

1. Detecte stack/frameworks pelo repo (`package.json`, lockfiles, Python, Rust, Go, Docker, mobile, etc.).
2. Leia `.gitignore` existente e preserve convencoes locais.
3. Adicione somente regras necessarias para impedir deps, builds, caches, temp, secrets, uploads e dados locais.
4. Rode verificacao com `git status --short --ignored`, `git check-ignore -v` para paths suspeitos e scan de arquivos rastreados.
5. Se algo proibido ja estiver tracked, pare e explique antes de qualquer remocao.

**Regras:**
- Responda no idioma em que o usuario escreve.
- Nunca `git add -A`; stage sempre por path.
- `.env`, `node_modules`, `.next`, `coverage`, `tmp`, `uploads`, `.cache`, `.local` e dados de cliente nunca entram no git.
- Excecao intencional precisa ser estreita e explicada.

Argumento opcional: `$ARGUMENTS` - contexto do projeto ou pasta suspeita.
