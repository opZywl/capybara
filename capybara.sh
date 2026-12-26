#!/usr/bin/env bash
# capybara.sh - Baixa a versao nova, instala o que faltar e abre o widget no Linux e no macOS.
# No Git Bash do Windows, chama o capybara.cmd.

set -u
cd "$(dirname "$0")" || exit 1

case "${OSTYPE:-}" in
  msys* | cygwin*) exec env -u MSYS_NO_PATHCONV cmd.exe //c '.\capybara.cmd' "$@" ;;
esac

ajuda() {
  echo
  echo "  bash capybara.sh [--sem-cswap]"
  echo
  echo "    sem opcao      baixa a versao nova, instala o que faltar e abre o widget"
  echo "    --sem-cswap    nao instala o gerenciador de contas"
  echo
}

erro() {
  echo
  echo "  Parei aqui. Corrija o item marcado com [X] e rode de novo."
  echo
  exit 1
}

confere() {
  echo "[1/5] Conferindo o computador..."
  if ! command -v git >/dev/null 2>&1; then
    echo "  [X] Falta o Git. Instale por https://git-scm.com/downloads"
    erro
  fi
  if ! command -v node >/dev/null 2>&1; then
    echo "  [X] Falta o Node.js. Instale o 22.12 ou mais novo por https://nodejs.org"
    erro
  fi
  if ! node -e 'const [a,b]=process.versions.node.split(".").map(Number);process.exit(a>22||(a===22&&b>=12)?0:1)'; then
    echo "  [X] O Node.js $(node -v) e antigo demais. O widget precisa do 22.12 ou mais novo: https://nodejs.org"
    erro
  fi
  echo "  [OK] Node.js $(node -v)"
  if [ ! -d "$HOME/.claude/projects" ]; then
    echo "  [AVISO] Nao achei a pasta $HOME/.claude/projects."
    echo "          O widget le o uso do Claude Code dali. Sem ela, ele abre zerado."
  fi
}

dependencias() {
  echo
  echo "[3/5] Dependencias do widget..."
  if cmp -s widget/package-lock.json widget/node_modules/.capybara-lock.json; then
    echo "  [OK] Em dia"
  else
    echo "  [..] npm install. Na primeira vez demora alguns minutos."
    if (cd widget && npm install --no-save --no-audit --no-fund); then
      cp widget/package-lock.json widget/node_modules/.capybara-lock.json
      echo "  [OK] Em dia"
    elif [ -f widget/node_modules/electron/package.json ]; then
      echo "  [AVISO] O npm install falhou. Sigo com as dependencias que ja estao aqui."
    else
      echo "  [X] O npm install falhou. Confira a internet e rode de novo."
      erro
    fi
  fi
  if ! acha_electron; then
    echo "  [..] Baixando o Electron"
    (cd widget/node_modules/electron && node install.js)
    if ! acha_electron; then
      echo "  [X] Nao deu para baixar o Electron. Confira a internet ou o proxy e rode de novo."
      erro
    fi
  fi
  echo "  [OK] Electron pronto"
}

acha_electron() {
  for ELECTRON in widget/node_modules/electron/dist/electron widget/node_modules/electron/dist/Electron.app/Contents/MacOS/Electron; do
    [ -x "$ELECTRON" ] && return 0
  done
  return 1
}

contas() {
  echo
  echo "[4/5] Gerenciador de contas..."
  if [ "$NOSWAP" = "1" ]; then
    echo "  [--] Pulado por --sem-cswap"
    return
  fi
  PY=""
  for p in python3 python3.14 python3.13 python3.12 python; do
    if "$p" -c 'import sys;sys.exit(sys.version_info<(3,12))' >/dev/null 2>&1; then
      PY="$p"
      break
    fi
  done
  for p in cswap "$HOME/.local/bin/cswap"; do
    if versao="$("$p" --version 2>/dev/null)"; then
      echo "  [OK] $versao ja instalado"
      return
    fi
  done
  if [ -z "$PY" ]; then
    echo "  [AVISO] Nao achei o Python 3.12 ou mais novo. O widget abre, mas sem as contas."
    echo "          Para ter as contas, instale o Python por https://www.python.org/downloads e rode de novo."
    return
  fi
  echo "  [..] Instalando"
  if command -v pipx >/dev/null 2>&1 && pipx install --python "$PY" ./claude-swap >/dev/null 2>&1; then
    echo "  [OK] cswap instalado"
  elif "$PY" -m pip install --user ./claude-swap --disable-pip-version-check --quiet >/dev/null 2>&1; then
    echo "  [OK] cswap instalado"
  else
    echo "  [AVISO] A instalacao do cswap falhou. O widget abre, mas sem as contas."
    echo "          Instale o pipx (sudo apt install pipx, ou brew install pipx) e rode de novo."
    return
  fi
  if ! command -v cswap >/dev/null 2>&1; then
    echo "       Para usar o nome cswap no terminal, inclua $HOME/.local/bin no PATH."
  fi
}

abre() {
  echo
  echo "[5/5] Abrindo o capybara..."
  # O terminal do VS Code / Claude Code exporta ELECTRON_RUN_AS_NODE=1, e com ela
  # require('electron') devolve uma string em vez da API. Limpar e obrigatorio.
  unset ELECTRON_RUN_AS_NODE
  registro="$(mktemp)"
  nohup "$ELECTRON" widget >"$registro" 2>&1 </dev/null &
  pid=$!
  for _ in 1 2 3 4 5 6; do
    sleep 1
    kill -0 "$pid" 2>/dev/null || break
  done
  if ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid"
    ec=$?
    if [ "$ec" -ne 0 ]; then
      echo "  [X] O widget nao abriu:"
      tail -5 "$registro" | sed 's/^/      /'
      if grep -q chrome-sandbox "$registro"; then
        echo "      Este Linux so deixa o Electron abrir com uma permissao a mais. Rode:"
        echo "      sudo chown root:root widget/node_modules/electron/dist/chrome-sandbox"
        echo "      sudo chmod 4755 widget/node_modules/electron/dist/chrome-sandbox"
      fi
      rm -f "$registro"
      erro
    fi
  fi
  rm -f "$registro"
  echo
  echo "  =========================================="
  echo "   capybara aberto, no canto de baixo, a direita"
  echo "  =========================================="
  echo
  echo "   > a engrenagem abre as configuracoes"
  echo "   > clique em uma conta para trocar. O botao direito abre as opcoes"
  echo "   > o X esconde. Para fechar: botao direito no icone perto do relogio, Sair"
  echo
}

NOSWAP=0
ATUALIZADO=0
for a in "$@"; do
  case "$a" in
    --sem-cswap) NOSWAP=1 ;;
    --ja-atualizado) ATUALIZADO=1 ;;
    --build) AVISA_BUILD=1 ;;
    --help | -h)
      ajuda
      exit 0
      ;;
  esac
done

if [ "$ATUALIZADO" = "0" ]; then
  echo
  echo "  =========================================="
  echo "   capybara - widget de uso do Claude"
  echo "  =========================================="
  echo
  if [ -n "${AVISA_BUILD:-}" ]; then echo "  [AVISO] --build so gera o programa no Windows. Aqui o widget abre pela pasta."; fi
  confere
  echo
  echo "[2/5] Baixando a versao nova..."
  bash ./update.sh --so-baixar || echo "  [AVISO] Sigo com a versao que ja esta neste computador."
  exec bash ./capybara.sh "$@" --ja-atualizado
fi

dependencias
contas
abre
exit 0
