@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

set "BUILD=0"
set "NOSWAP=0"
for %%a in (%*) do (
  if /i "%%~a"=="--build" set "BUILD=1"
  if /i "%%~a"=="--sem-cswap" set "NOSWAP=1"
  if /i "%%~a"=="--help" goto :ajuda
)

echo.
echo   ==========================================
echo    capybara - widget de uso do Claude
echo   ==========================================
echo.

echo [1/6] Checando o ambiente...

where git >nul 2>&1
if errorlevel 1 (
  echo   [X] git nao encontrado. Instale em https://git-scm.com
  goto :erro
)

where node >nul 2>&1
if errorlevel 1 (
  echo   [X] Node.js nao encontrado. Instale a LTS em https://nodejs.org
  goto :erro
)
for /f "tokens=1 delims=v." %%v in ('node -v') do set "NODEMAJOR=%%v"
if !NODEMAJOR! LSS 18 (
  echo   [X] Node !NODEMAJOR! e antigo demais. O Electron precisa de Node 18 ou mais novo.
  goto :erro
)
for /f "tokens=*" %%v in ('node -v') do echo   [OK] Node %%v

if not exist "%USERPROFILE%\.claude\projects" (
  echo   [!] %USERPROFILE%\.claude\projects nao existe.
  echo       O widget le os logs do Claude Code dali - sem isso ele abre zerado.
)

echo.
echo [2/6] Atualizando o repositorio...
git rev-parse --is-inside-work-tree >nul 2>&1
if errorlevel 1 (
  echo   [!] Esta pasta nao e um repositorio git - pulando o pull.
) else (
  git pull --rebase --autostash
  if errorlevel 1 (
    echo   [!] git pull falhou. Seguindo com o que ja esta na maquina.
  ) else (
    echo   [OK] Repositorio atualizado
  )
)

echo.
echo [3/6] Dependencias do widget...
if not exist "widget\node_modules\electron\package.json" (
  echo   [..] npm install - primeira vez demora um pouco
  pushd widget
  call npm install --no-audit --no-fund
  set "NPMERR=!errorlevel!"
  popd
  if not "!NPMERR!"=="0" (
    echo   [X] npm install falhou.
    goto :erro
  )
) else (
  echo   [OK] Dependencias ja instaladas
)

if not exist "widget\node_modules\electron\dist\electron.exe" (
  echo   [..] Baixando o binario do Electron
  pushd widget\node_modules\electron
  node install.js
  popd
  if not exist "widget\node_modules\electron\dist\electron.exe" (
    echo   [X] Nao foi possivel baixar o Electron. Verifique a conexao ou o proxy.
    goto :erro
  )
)
echo   [OK] Electron pronto

echo.
echo [4/6] claude-swap (cswap)...
if "%NOSWAP%"=="1" (
  echo   [--] pulado por --sem-cswap
  goto :depoisdocswap
)
where python >nul 2>&1
if errorlevel 1 (
  echo   [!] Python nao encontrado - o widget abre, mas sem o painel do cswap.
  goto :depoisdocswap
)
set "CSWAPBIN="
for /f "tokens=*" %%p in ('where cswap 2^>nul') do if not defined CSWAPBIN set "CSWAPBIN=%%p"
if defined CSWAPBIN (
  for /f "tokens=2" %%v in ('"!CSWAPBIN!" --version 2^>nul') do set "CSWAPVER=%%v"
  echo   [OK] cswap !CSWAPVER! ja instalado
) else (
  echo   [..] Instalando o cswap a partir de claude-swap\
  python -m pip install --user ".\claude-swap" --disable-pip-version-check --quiet
  if errorlevel 1 (
    echo   [!] Instalacao do cswap falhou - o widget abre sem o painel dele.
  ) else (
    echo   [OK] cswap instalado
    echo   [!] Se "cswap" nao for reconhecido num terminal novo, adicione ao PATH:
    python -c "import site,os;print('       '+os.path.join(site.USER_BASE,'Scripts'))" 2>nul
  )
)
:depoisdocswap

echo.
if "%BUILD%"=="1" (
  echo [5/6] Gerando o executavel...
  rem O exe aberto segura a pasta dist e o build morre com EBUSY. Fechar antes
  rem faz parte de reconstruir - o widget reabre no passo seguinte.
  tasklist /fi "imagename eq Capybara.exe" 2>nul | find /i "Capybara.exe" >nul
  if not errorlevel 1 (
    echo   Fechando o capybara que esta aberto para poder reconstruir...
    taskkill /im Capybara.exe /f >nul 2>&1
    timeout /t 2 /nobreak >nul
  )
  pushd widget
  set "ELECTRON_RUN_AS_NODE="
  call npm run dist:win
  set "BUILDERR=!errorlevel!"
  popd
  if not "!BUILDERR!"=="0" (
    echo   [X] Build falhou.
    goto :erro
  )
  echo   [OK] widget\dist\win-unpacked\Capybara.exe
) else (
  echo [5/6] Build - pulado ^(use --build para gerar o .exe^)
)

echo.
echo [6/6] Abrindo o capybara...
rem So um widget por vez: se ja houver um, o segundo processo encerra sozinho e
rem traz a janela que ja estava aberta pra frente.
tasklist /fi "imagename eq Capybara.exe" 2>nul | find /i "Capybara.exe" >nul
if not errorlevel 1 echo   [!] Ja tem um capybara aberto - vou trazer ele pra frente.

rem O terminal do VS Code / Claude Code exporta ELECTRON_RUN_AS_NODE=1, e com ela
rem require('electron') devolve uma string em vez da API. Limpar e obrigatorio.
set "ELECTRON_RUN_AS_NODE="

if "%BUILD%"=="1" (
  start "" "widget\dist\win-unpacked\Capybara.exe"
) else (
  start "" "widget\node_modules\electron\dist\electron.exe" "widget"
)

timeout /t 6 /nobreak >nul
tasklist /fi "imagename eq electron.exe" 2>nul | find /i "electron.exe" >nul
if errorlevel 1 (
  tasklist /fi "imagename eq Capybara.exe" 2>nul | find /i "Capybara.exe" >nul
  if errorlevel 1 (
    echo   [X] O widget nao subiu.
    echo       Rode "npm start" dentro de widget\ num terminal comum para ver o erro.
    goto :erro
  )
)

echo.
echo   ==========================================
echo    capybara no ar, canto inferior direito
echo   ==========================================
echo.
echo    ^> a engrenagem abre as configuracoes
echo    ^> clique numa conta troca de conta; botao direito abre as opcoes
echo    ^> atalho "Capybara" na area de trabalho para abrir depois
echo.
echo    Abre so um por vez. Para fechar: X do widget.
echo.
endlocal
exit /b 0

:ajuda
echo.
echo   capybara.cmd [--build] [--sem-cswap]
echo.
echo     (sem flag)     instala o que faltar e abre o widget
echo     --build        gera widget\dist\win-unpacked\Capybara.exe antes de abrir
echo     --sem-cswap    nao instala o claude-swap
echo.
endlocal
exit /b 0

:erro
echo.
echo   Instalacao interrompida. Corrija o item marcado com [X] e rode de novo.
echo.
endlocal
exit /b 1
