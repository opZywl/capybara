@echo off
REM Launcher Windows para sync.ps1
REM Uso: sync.cmd                (foreground, ja faz git pull --rebase antes por DEFAULT)
REM      sync.cmd --background    (silencioso, fire-and-forget, tambem com pull)
REM      sync.cmd --no-pull       (pula o pull automatico)

if "%1"=="--background" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0sync.ps1" %* >nul 2>&1
    exit /b 0
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync.ps1" %*
