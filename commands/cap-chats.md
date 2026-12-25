---
name: cap-chats
description: Atalho capybara — backup/restore das conversas .jsonl do Claude Code (raw, via capybara). Use pra versionar chats no git e puxa-los em outro PC.
---

# /cap-chats — Backup e restore de conversas .jsonl

As conversas do Claude Code (`*.jsonl`) ficam soltas na raiz de `~/.claude/projects/<encoded>/`
(fora de `memory/`). Este atalho versiona elas no repo capybara-memory pra aparecerem na aba
**Local** do seletor de sessoes em outro PC.

Se o terminal nao achar o `chats.cmd`, rode pelo caminho completo da pasta em que o capybara foi clonado.

## Status (o que tem local x backupeado)

```bash
chats.cmd
```

## Backup (captura + commit + push)

```bash
chats.cmd backup
```

Delega pro `sync.cmd`, que ja inclui os chats. Roda automatico tambem no fim de cada
sessao (hook SessionEnd) e em qualquer `/cap-sync`.

## Restore (no OUTRO PC, com o `capybara-memory` clonado e atualizado)

```bash
chats.cmd restore
```

Copia `capybara-memory/backups/projects/<proj>/chats/*.jsonl` pra pasta encoded local de cada projeto.
Add-only: nunca sobrescreve sessao existente. Se algum vier como ponteiro LFS, rode antes
`git lfs pull` no `capybara-memory`. Com as memorias desligadas neste PC, o restore nao roda.

## Escopo (quais projetos tem chat capturado)

Controlado por `chat_projects` em `sources.json` (per-machine, gitignored). Vazio, nenhuma conversa
eh copiada. Pra adicionar, escreva o nome da pasta do projeto na lista.

## Arquivos grandes (> 100MB)

O limite do GitHub e 100MB/arquivo. Conversa maior que isso precisa do **Git LFS**: instale o `git-lfs`
nos dois PCs e ponha no `.gitattributes` do `capybara-memory` a regra do projeto, por exemplo
`backups/projects/minha-loja/chats/*.jsonl filter=lfs diff=lfs merge=lfs -text`.

## Nao e pra comprimir

Os `.jsonl` sao guardados **raw** (sem zip), byte-a-byte identicos, pra abrirem direto.
