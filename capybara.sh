#!/usr/bin/env bash
# Equivalente do capybara.cmd para Linux/Mac/Git Bash.
set -u
cd "$(dirname "$0")"

BUILD=0
NOSWAP=0
for a in "$@"; do
  case "$a" in
    --build) BUILD=1 ;;
    --sem-cswap) NOSWAP=1 ;;
    --help)
      echo "capybara.sh [--build] [--sem-cswap]"
      exit 0
      ;;
  esac
done

erro() {
  echo
  echo "  [X] $1"
  echo "  Instalacao interrompida."
  exit 1
}

echo
echo "  =========================================="
echo "   capybara - widget de uso do Claude"
echo "  =========================================="
echo

echo "[1/6] Checando o ambiente..."
command -v git >/dev/null 2>&1 || erro "git nao encontrado."
command -v node >/dev/null 2>&1 || erro "Node.js nao encontrado. Instale a LTS em https://nodejs.org"
NODEMAJOR=$(node -v | sed 's/^v//; s/\..*//')
[ "$NODEMAJOR" -ge 18 ] || erro "Node $NODEMAJOR e antigo demais. O Electron precisa de 18+."
echo "  [OK] Node $(node -v)"
[ -d "$HOME/.claude/projects" ] || echo "  [!] $HOME/.claude/projects nao existe - o widget abre zerado."

echo
echo "[2/6] Atualizando o repositorio..."
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git pull --rebase --autostash && echo "  [OK] Repositorio atualizado" || echo "  [!] git pull falhou; seguindo."
else
  echo "  [!] Nao e um repositorio git - pulando o pull."
fi

echo
echo "[3/6] Dependencias do widget..."
if [ ! -f widget/node_modules/electron/package.json ]; then
  echo "  [..] npm install - primeira vez demora um pouco"
  (cd widget && npm install --no-audit --no-fund) || erro "npm install falhou."
else
  echo "  [OK] Dependencias ja instaladas"
fi
if [ ! -e widget/node_modules/electron/dist/electron ] && [ ! -e widget/node_modules/electron/dist/electron.exe ]; then
  echo "  [..] Baixando o binario do Electron"
  (cd widget/node_modules/electron && node install.js) || erro "Nao foi possivel baixar o Electron."
fi
echo "  [OK] Electron pronto"

echo
echo "[4/6] claude-swap (cswap)..."
if [ "$NOSWAP" = "1" ]; then
  echo "  [--] pulado por --sem-cswap"
elif command -v cswap >/dev/null 2>&1; then
  echo "  [OK] $(cswap --version) ja instalado"
elif command -v python3 >/dev/null 2>&1; then
  python3 -m pip install --user ./claude-swap --disable-pip-version-check --quiet &&
    echo "  [OK] cswap instalado" || echo "  [!] Instalacao do cswap falhou - widget abre sem o painel dele."
else
  echo "  [!] Python nao encontrado - o widget abre sem o painel do cswap."
fi

echo
if [ "$BUILD" = "1" ]; then
  echo "[5/6] Gerando o executavel..."
  (cd widget && ELECTRON_RUN_AS_NODE= npm run dist:win) || erro "Build falhou."
  echo "  [OK] widget/dist/"
else
  echo "[5/6] Build - pulado (use --build)"
fi

echo
echo "[6/6] Abrindo o capybara..."
# O terminal do VS Code / Claude Code exporta ELECTRON_RUN_AS_NODE=1, e com ela
# require('electron') devolve uma string em vez da API. Limpar e obrigatorio.
unset ELECTRON_RUN_AS_NODE
(cd widget && npx electron . >/dev/null 2>&1 &)
sleep 5

echo
echo "  =========================================="
echo "   capybara no ar, canto inferior direito"
echo "  =========================================="
echo
echo "   > a engrenagem abre as configuracoes"
echo "   > configuracoes > claude-swap: contas, auto-switch e limites"
echo "   > clique numa conta troca de conta; botao direito abre as opcoes"
echo
