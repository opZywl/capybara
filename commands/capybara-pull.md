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
cd "$(git rev-parse --show-toplevel)" || exit 1
branch=$(git branch --show-current); antes=$(git rev-parse HEAD)
echo "Repo:   $PWD"
echo "Branch: ${branch:-(detached HEAD)}"

git fetch --all --prune --tags || git fetch --prune --tags || { echo "ERRO: fetch falhou (rede/remote?)."; exit 1; }

alvo=$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null) || alvo=""; de=()
if [ -z "$alvo" ] && [ -n "$branch" ] && git rev-parse -q --verify "origin/$branch" >/dev/null; then
  alvo="origin/$branch"; de=(origin "$branch")
fi

if [ -z "$alvo" ]; then
  echo "AVISO: branch sem upstream configurado - nada pra puxar."
elif ! git merge-base HEAD "$alvo" >/dev/null; then
  echo "ERRO: o projeto recomecou do zero no servidor. Nada foi mexido."; exit 1
else
  # Arquivo que so existe aqui (um .env, por exemplo) e tem o nome de um que vai chegar.
  guarda="$(git rev-parse --git-path capybara-nao-rastreados)/$(date +%Y%m%d-%H%M%S)"
  git diff --name-only -z --no-renames --diff-filter=A HEAD "$alvo" | while IFS= read -r -d '' arq; do
    if [ -f "$arq" ] && ! git ls-files --error-unmatch -- ":(literal)$arq" >/dev/null 2>&1; then
      mkdir -p "$(dirname "$guarda/$arq")" && mv "$arq" "$guarda/$arq" && echo "GUARDADO: $arq em $guarda"
    fi
  done
  git -c submodule.recurse=false pull --rebase --autostash "${de[@]}" || exit 1
fi

if [ -f .gitmodules ]; then
  echo "Submodules..."
  git config -z -f .gitmodules --get-regexp '\.path$' | while IFS= read -r -d '' linha; do
    sub="${linha#*$'\n'}"
    if [ -e "$sub/.git" ] && [ "$(git -C "$sub" rev-list --count HEAD --not --remotes --tags)" != 0 ] &&
       [ "$(git -C "$sub" rev-parse HEAD)" != "$(git rev-parse -q --verify "$antes:$sub")" ]; then
      echo "AVISO: $sub tem commit que so existe aqui; ficou como estava."
    else
      git submodule update --init --recursive -- "$sub" </dev/null
    fi
  done
fi

if git lfs version >/dev/null 2>&1 && [ -n "$(git lfs ls-files 2>/dev/null)" ]; then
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
- **Arquivo que so existe aqui:** se o que chega tem o mesmo nome (um `.env`, por exemplo), o seu vai para
  `.git/capybara-nao-rastreados/` antes de puxar. A saida mostra `GUARDADO:`; diga ao usuario onde ficou.
- **Sem upstream:** avisa e nao faz besteira.
- **Submodules + LFS:** atualizados automaticamente so se o repo usar. Submodule com commit que ainda nao foi
  enviado fica como estava, e a saida avisa.

## Nao faz

Push, commit, `reset --hard`, nem troca de branch. So atualiza a branch atual com o remoto.
