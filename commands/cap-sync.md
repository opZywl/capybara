---
name: cap-sync
description: Atalho capybara — roda sync.cmd do repo capybara (espelha memory no capybara-memory, commita e pusha). Use apos gravar/editar/apagar *.md em ~/.claude/projects/c--*/memory/. Com as memorias desligadas neste PC ele nao envia nada, e esta certo assim.
---

# /cap-sync — Sync de memoria

Execute no Bash:

```bash
sync.cmd
```

Se o terminal nao achar, rode pelo caminho completo da pasta em que o capybara foi clonado. Em Linux, Mac ou Git Bash, `bash <pasta-do-capybara>/sync.sh`.

## Quando usar

Toda vez que gravar/editar/apagar `*.md` em `~/.claude/projects/c--*/memory/` (QUALQUER projeto, nao so capybara), rodar isso no FINAL — antes de responder ao usuario.

Sem isso, a memoria fica so na maquina atual. O sync espelha em `capybara-memory/backups/projects/<proj>/memory/` e faz push pro repositorio privado do usuario.

## Se responder "memorias desligadas neste PC"

O usuario desligou o envio nesta maquina. Nao e erro. Nao rode `memoria.cmd ligar`, nem commit ou push no `capybara-memory`, sem ele pedir. `memoria.cmd` sozinho mostra o estado.

## Se push falhar por conflito remoto

O sync resolve sozinho: parte do `origin/main`, copia as memorias daqui por cima e envia. Os commits que so existiam aqui ficam guardados num ramo `conflito-<data>` do `capybara-memory`. Se ainda assim o push falhar, outro PC enviou no meio: rode o `sync.cmd` de novo.

Fonte local `~/.claude/.../memory/` eh sempre autoritativa.

## Flags uteis

- `--dry-run` — mostra o que faria sem alterar
- `--no-pull` — pula o `git pull --rebase` que ele faz antes
- `--check-only` — so reporta drift, nao sincroniza
- `--background` — roda solto, sem segurar o terminal

Sem argumentos por padrao roda full sync + commit + push.
