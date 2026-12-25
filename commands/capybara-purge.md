---
name: capybara-purge
description: cswap purge - remove TODOS os dados do claude-swap. Atalho capybara pro claude-swap (multi-account switcher do Claude Code).
---

# /capybara-purge - cswap purge

remove TODOS os dados do claude-swap.

Rode no Bash, encaminhando os argumentos passados apos o comando:

```bash
cswap purge $ARGUMENTS
```

**Destrutivo:** confirme o alvo antes de rodar; nao ha desfazer.

O binario `cswap` fica em `~/.local/bin` (instalado via `uv tool install` a partir de `claude-swap/`). Flags e detalhes completos: `claude-swap/README.md`.