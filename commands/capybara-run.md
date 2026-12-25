---
name: capybara-run
description: cswap run - roda o Claude Code como uma conta so neste terminal (session mode). Atalho capybara pro claude-swap (multi-account switcher do Claude Code).
---

# /capybara-run - cswap run

roda o Claude Code como uma conta so neste terminal (session mode).

Rode no Bash, encaminhando os argumentos passados apos o comando:

```bash
cswap run $ARGUMENTS
```

**Interativo / long-running:** rode direto no seu terminal - o Claude Code nao renderiza TUI/loop. O bloco acima e a referencia do comando.

O binario `cswap` fica em `~/.local/bin` (instalado via `uv tool install` a partir de `claude-swap/`). Flags e detalhes completos: `claude-swap/README.md`.