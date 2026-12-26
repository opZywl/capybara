@echo off
setlocal disabledelayedexpansion
cd /d "%~dp0"
setlocal enabledelayedexpansion

set "BUILD=0"
set "NOSWAP=0"
set "ATUALIZADO=0"
for %%a in (%*) do (
  if /i "%%~a"=="--build" set "BUILD=1"
  if /i "%%~a"=="--sem-cswap" set "NOSWAP=1"
  if /i "%%~a"=="--ja-atualizado" set "ATUALIZADO=1"
  if /i "%%~a"=="--help" goto :ajuda
)
if "%ATUALIZADO%"=="1" goto :dependencias

echo.
echo   ==========================================
echo    capybara - widget de uso do Claude
echo   ==========================================
echo.

echo [1/6] Conferindo o computador...

where git >nul 2>&1
if errorlevel 1 (
  echo   [X] Falta o Git. Rode: winget install Git.Git
  goto :erro
)

where node >nul 2>&1
if errorlevel 1 (
  echo   [X] Falta o Node.js. Rode: winget install OpenJS.NodeJS.LTS
  goto :erro
)
for /f "tokens=*" %%v in ('node -v') do set "NODEVER=%%v"
node -e "const [a,b]=process.versions.node.split('.').map(Number);process.exit(a>22||(a===22&&b>=12)?0:1)"
if errorlevel 1 (
  echo   [X] O Node.js !NODEVER! e antigo demais. O widget precisa do 22.12 ou mais novo.
  echo       Rode: winget install OpenJS.NodeJS.LTS
  goto :erro
)
echo   [OK] Node.js !NODEVER!

if not exist "%USERPROFILE%\.claude\projects" (
  echo   [AVISO] Nao achei a pasta %USERPROFILE%\.claude\projects.
  echo           O widget le o uso do Claude Code dali. Sem ela, ele abre zerado.
)

echo.
echo [2/6] Baixando a versao nova...
rem O pull pode trocar este arquivo. Dentro dos parenteses o cmd ja leu tudo, e a versao nova comeca do zero.
(
  cmd /d /c .\update.cmd --so-baixar
  if errorlevel 1 echo   [AVISO] Sigo com a versao que ja esta neste computador.
  call .\capybara.cmd %* --ja-atualizado
  exit /b !errorlevel!
)

:dependencias
echo.
echo [3/6] Dependencias do widget...
fc /b "widget\package-lock.json" "widget\node_modules\.capybara-lock.json" >nul 2>&1
if not errorlevel 1 (
  echo   [OK] Em dia
  goto :electron
)
call :aberto
if not errorlevel 1 (
  echo   [X] As dependencias mudaram e o capybara esta aberto.
  echo       Clique com o botao direito no icone dele, perto do relogio, em Sair, e rode de novo.
  goto :erro
)
echo   [..] npm install. Na primeira vez demora alguns minutos.
pushd widget
call npm install --no-save --no-audit --no-fund
set "NPMERR=!errorlevel!"
popd
if "!NPMERR!"=="0" (
  copy /y "widget\package-lock.json" "widget\node_modules\.capybara-lock.json" >nul
  echo   [OK] Em dia
) else if exist "widget\node_modules\electron\package.json" (
  echo   [AVISO] O npm install falhou. Sigo com as dependencias que ja estao aqui.
) else (
  echo   [X] O npm install falhou. Confira a internet e rode de novo.
  goto :erro
)

:electron
if not exist "widget\node_modules\electron\dist\electron.exe" (
  echo   [..] Baixando o Electron
  pushd widget\node_modules\electron
  node install.js
  popd
  if not exist "widget\node_modules\electron\dist\electron.exe" (
    echo   [X] Nao deu para baixar o Electron. Confira a internet ou o proxy e rode de novo.
    goto :erro
  )
)
echo   [OK] Electron pronto

echo.
echo [4/6] Gerenciador de contas...
if "%NOSWAP%"=="1" (
  echo   [--] Pulado por --sem-cswap
  goto :programa
)
set "PY="
for %%p in ("python" "py -3") do if not defined PY (
  %%~p -c "import sys;sys.exit(sys.version_info<(3,12))" >nul 2>&1
  if not errorlevel 1 set "PY=%%~p"
)
set "CSWAPVER="
for /f "tokens=2" %%v in ('cswap --version 2^>nul') do set "CSWAPVER=%%v"
if not defined CSWAPVER if defined PY for /f "tokens=2" %%v in ('!PY! -m claude_swap --version 2^>nul') do set "CSWAPVER=%%v"
if defined CSWAPVER (
  echo   [OK] cswap !CSWAPVER! ja instalado
  goto :programa
)
if not defined PY (
  echo   [AVISO] Nao achei o Python 3.12 ou mais novo. O widget abre, mas sem as contas.
  echo           Para ter as contas, rode winget install Python.Python.3.13 e tente de novo em outro terminal.
  goto :programa
)
echo   [..] Instalando
!PY! -m pip install --user ".\claude-swap" --disable-pip-version-check --quiet
if errorlevel 1 (
  echo   [AVISO] A instalacao do cswap falhou. O widget abre, mas sem as contas.
  goto :programa
)
echo   [OK] cswap instalado
where cswap >nul 2>&1
if errorlevel 1 (
  echo        Para usar o nome cswap no terminal, inclua esta pasta no Path:
  !PY! -c "import sysconfig;print('        '+sysconfig.get_path('scripts','nt_user'))"
)

:programa
echo.
if not "%BUILD%"=="1" (
  echo [5/6] Gerar o programa: pulado ^(use --build para gerar^)
  goto :abrir
)
echo [5/6] Gerando o programa...
rem O exe aberto segura a pasta dist e o build morre com EBUSY. O widget reabre no passo seguinte.
tasklist /fi "imagename eq Capybara.exe" 2>nul | find /i "Capybara.exe" >nul
if not errorlevel 1 (
  echo   Fechando o capybara que esta aberto, para poder trocar...
  taskkill /im Capybara.exe /f >nul 2>&1
  ping -n 3 127.0.0.1 >nul
)
pushd widget
set "ELECTRON_RUN_AS_NODE="
call npm run dist:win
set "BUILDERR=!errorlevel!"
popd
if not "!BUILDERR!"=="0" (
  echo   [X] Nao deu para gerar o programa.
  goto :erro
)
echo   [OK] widget\dist\win-unpacked\Capybara.exe

:abrir
echo.
echo [6/6] Abrindo o capybara...
rem O terminal do VS Code / Claude Code exporta ELECTRON_RUN_AS_NODE=1, e com ela
rem require('electron') devolve uma string em vez da API. Limpar e obrigatorio.
set "ELECTRON_RUN_AS_NODE="
if "%BUILD%"=="1" (
  start "" "widget\dist\win-unpacked\Capybara.exe"
) else (
  start "" "widget\node_modules\electron\dist\electron.exe" "widget"
)

ping -n 7 127.0.0.1 >nul
tasklist /fi "imagename eq electron.exe" 2>nul | find /i "electron.exe" >nul
if errorlevel 1 (
  tasklist /fi "imagename eq Capybara.exe" 2>nul | find /i "Capybara.exe" >nul
  if errorlevel 1 (
    echo   [X] O widget nao abriu. Para ver o erro, entre na pasta widget e rode npm start.
    goto :erro
  )
)

echo.
echo   ==========================================
echo    capybara aberto, no canto de baixo, a direita
echo   ==========================================
echo.
echo    ^> a engrenagem abre as configuracoes
echo    ^> clique em uma conta para trocar. O botao direito abre as opcoes
echo    ^> o X esconde. Para fechar: botao direito no icone perto do relogio, Sair
echo.
exit /b 0

:aberto
powershell.exe -NoProfile -Command "$p=(Resolve-Path 'widget').Path+'\'; exit [int](-not @(Get-Process electron,Capybara -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($p,'OrdinalIgnoreCase') }).Count)"
exit /b

:ajuda
echo.
echo   capybara.cmd [--build] [--sem-cswap]
echo.
echo     sem opcao      baixa a versao nova, instala o que faltar e abre o widget
echo     --build        gera widget\dist\win-unpacked\Capybara.exe e abre por ele
echo     --sem-cswap    nao instala o gerenciador de contas
echo.
exit /b 0

:erro
echo.
echo   Parei aqui. Corrija o item marcado com [X] e rode de novo.
echo   Se instalou alguma coisa agora, abra outro terminal antes.
echo.
exit /b 1
