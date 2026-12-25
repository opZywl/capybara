---
name: cap-fix
description: Atalho capybara — debug sistematico (4 fases de root cause). Use quando algo nao funciona e voce nao sabe por que.
---

# /cap-fix — Systematic debugging

Invoque `capybara-systematic-debugging` IMEDIATAMENTE (Skill tool). NAO comece a tentar fixes ad-hoc, NAO leia codigo aleatorio, NAO peca mais contexto antes da skill.

A skill vai te guiar por 4 fases:
1. **Reproduce** — confirma o bug com uma reproducao deterministica
2. **Isolate** — bissecciona ate achar a unidade onde o bug vive
3. **Understand** — entende a causa raiz (nao so o sintoma)
4. **Fix + verify** — corrige na raiz, escreve teste de regressao, confirma que outros testes nao quebraram

**Regras (valem mais que o default da skill):**
- Responda no idioma em que o usuario escreve.
- Fix na causa raiz, nao no sintoma. Nao adicionar try/catch generico pra mascarar.
- Apos o fix, rodar suite relevante (`npm test`, `pytest`, `cargo test`, etc.) e mostrar resultado.
- Se o `CLAUDE.md` do projeto protege algum arquivo, pare e pergunte antes de tocar nele.

Argumento opcional: `$ARGUMENTS` — descricao curta do bug. Se vier vazio, peca repro steps ao usuario antes de invocar a skill.
