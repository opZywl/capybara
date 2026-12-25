---
name: capybara-auto
description: cswap auto - auto-troca quando perto do limite (bare e loop; use --once pra 1 tick). Atalho capybara pro claude-swap (multi-account switcher do Claude Code).
---

# /capybara-auto - cswap auto

auto-troca quando perto do limite (bare e loop; use --once pra 1 tick).

Rode no Bash, encaminhando os argumentos passados apos o comando:

```bash
cswap auto $ARGUMENTS
```

**Interativo / long-running:** rode direto no seu terminal - o Claude Code nao renderiza TUI/loop. O bloco acima e a referencia do comando.

O binario `cswap` fica em `~/.local/bin` (instalado via `uv tool install` a partir de `claude-swap/`). Flags e detalhes completos: `claude-swap/README.md`.