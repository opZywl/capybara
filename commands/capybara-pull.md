---
name: capybara-pull
description: Atalho capybara — atualiza 100% o projeto ATUAL (qualquer que seja) via git pull. Faz fetch + pull --rebase --autostash + submodules + Git LFS na pasta em que voce esta.
---

# /capybara-pull — Atualiza o projeto atual 100%

Atualiza o repositorio git da pasta **atual** (independente de qual projeto seja):
`fetch`, `pull --rebase --autostash`, submodules e Git LFS. Nao depende do repo capybara —
roda direto no projeto em que a sessao esta aberta.

Execute exatamente este Bash na pasta do projeto atual:

```bash
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "ERRO: nao e um repositorio git."; exit 1; }
root=$(git rev-parse --show-toplevel); branch=$(git branch --show-current)
echo "Repo:   $root"
echo "Branch: ${branch:-(detached HEAD)}"

git fetch --all --prune || { echo "ERRO: fetch falhou (rede/remote?)."; exit 1; }

if git rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
  git pull --rebase --autostash
elif [ -n "$branch" ] && git rev-parse --verify "origin/$branch" >/dev/null 2>&1; then
  git pull --rebase --autostash origin "$branch"
else
  echo "AVISO: branch sem upstream configurado - nada pra puxar."
fi

if [ -f "$root/.gitmodules" ]; then echo "Submodules..."; git submodule update --init --recursive; fi

if command -v git-lfs >/dev/null 2>&1 && [ -n "$(git lfs ls-files 2>/dev/null)" ]; then
  echo "Git LFS pull..."; git lfs pull
fi

echo "OK - projeto atualizado."
```

Depois de rodar, **reporte pro usuario** o que mudou (novos commits puxados ou "ja estava atualizado")
com base na saida.

## Comportamento

- **rebase + autostash:** guarda suas mudancas locais, puxa do remoto, e recoloca por cima. Sem merge commit.
- **Conflito de rebase:** o git para e lista os arquivos. NAO force nada — avise o usuario pra resolver e rodar
  `git rebase --continue`, ou `git rebase --abort` pra desistir.
- **Sem upstream:** avisa e nao faz besteira.
- **Submodules + LFS:** atualizados automaticamente so se o repo usar.

## Nao faz

Push, commit, `reset --hard`, nem troca de branch. So atualiza a branch atual com o remoto.
