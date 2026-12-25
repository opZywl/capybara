---
name: capybara-menubar
description: cswap menubar - app de menu bar (so macOS). Atalho capybara pro claude-swap (multi-account switcher do Claude Code).
---

# /capybara-menubar - cswap menubar

app de menu bar (so macOS).

Rode no Bash, encaminhando os argumentos passados apos o comando:

```bash
cswap menubar $ARGUMENTS
```

**Interativo / long-running:** rode direto no seu terminal - o Claude Code nao renderiza TUI/loop. O bloco acima e a referencia do comando.

O binario `cswap` fica em `~/.local/bin` (instalado via `uv tool install` a partir de `claude-swap/`). Flags e detalhes completos: `claude-swap/README.md`.