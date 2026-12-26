#!/usr/bin/env bash
# update.sh - Baixa a versao nova do capybara, envia o que voce mudou neste PC, traz o que veio do outro e reinstala as skills
# Flags: --so-baixar (so a versao nova), --no-setup (baixa e envia), --force-clean (joga fora o que voce mudou nesta pasta)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${REPO_ROOT}/lib-paths.sh"

SO_BAIXAR=0
SEM_SETUP=0
LIMPA=0
for arg in "$@"; do
    case "$arg" in
        --so-baixar) SO_BAIXAR=1 ;;
        --no-setup) SEM_SETUP=1 ;;
        --force-clean) LIMPA=1 ;;
    esac
done

no_repo() { git -C "$REPO_ROOT" "$@"; }

rebase_parado() { [[ -d "${REPO_ROOT}/.git/rebase-merge" || -d "${REPO_ROOT}/.git/rebase-apply" ]]; }

atualiza_pasta() {
    local antes saida novidades
    if [[ ! -e "${REPO_ROOT}/.git" ]]; then
        echo "Esta pasta nao veio de um git clone, entao nao da para baixar a versao nova por aqui."
        return 1
    fi
    if rebase_parado; then
        echo "Ha um git rebase parado nesta pasta. Termine com git rebase --continue ou desfaca com git rebase --abort, e rode de novo."
        return 1
    fi
    if [[ "$LIMPA" == "1" && -n "$(no_repo status --porcelain 2>/dev/null)" ]]; then
        echo "Jogando fora o que voce mudou nesta pasta (--force-clean)."
        no_repo reset --hard HEAD >/dev/null 2>&1
        no_repo clean -fd >/dev/null 2>&1
    fi
    antes="$(no_repo rev-parse HEAD 2>/dev/null)"
    if ! saida="$(no_repo pull --rebase --autostash origin main 2>&1)"; then
        if rebase_parado; then
            no_repo rebase --abort >/dev/null 2>&1
            echo "A versao nova mexe nas mesmas linhas que os commits que voce fez nesta pasta. Deixei tudo como estava."
            echo "Para juntar os dois na mao: git pull --rebase origin main"
        else
            echo "Nao deu para baixar a versao nova:"
            tail -5 <<< "$saida" | sed 's/^/  /'
        fi
        return 1
    fi
    if [[ -n "$(no_repo ls-files --unmerged)" ]]; then
        if [[ -z "$(no_repo stash list)" ]]; then
            echo "A versao nova brigou com o que voce mudou nesta pasta. Resolva os arquivos marcados no git status e rode de novo."
            return 1
        fi
        no_repo reset --hard HEAD >/dev/null 2>&1
        echo "A versao nova mexe nas mesmas linhas que voce mudou nesta pasta. Fiquei com a nova e guardei a sua."
        echo "Para ver a sua: git stash show -p"
    fi
    novidades="$(no_repo log --format=%s --no-merges "${antes}..FETCH_HEAD" 2>/dev/null)"
    if [[ -z "$novidades" ]]; then
        echo "Voce ja esta na versao mais nova."
    else
        echo "Versao nova baixada. O que mudou:"
        head -8 <<< "$novidades" | sed 's/^/  - /'
        if [[ "$(wc -l <<< "$novidades")" -gt 8 ]]; then echo "  - e mais. Para ver tudo: git log"; fi
    fi
    return 0
}

if [[ "$SO_BAIXAR" == "1" ]]; then
    atualiza_pasta
    exit
fi

echo "=== 1/4 Baixando a versao nova ==="
atualiza_pasta || exit 1

echo
echo "=== 2/4 Enviando o que mudou neste PC ==="
if BLOQUEIO="$(memoria_bloqueio "$REPO_ROOT")"; then
    echo "Nada enviado: ${BLOQUEIO}"
elif ! bash "${REPO_ROOT}/sync.sh"; then
    echo "O envio falhou. Parei antes do setup, pra nao restaurar memoria pela metade."
    exit 1
fi

echo
if [[ "$SEM_SETUP" == "1" ]]; then
    echo "=== 3/4 Trazer e reinstalar: pulado por --no-setup ==="
else
    echo "=== 3/4 Trazendo o que veio de outro PC e reinstalando as skills ==="
    if ! bash "${REPO_ROOT}/setup.sh"; then
        echo "O setup falhou."
        exit 1
    fi
fi

echo
echo "=== 4/4 Como ficou ==="
bash "${REPO_ROOT}/status.sh"
echo
echo "Pronto."
exit 0
