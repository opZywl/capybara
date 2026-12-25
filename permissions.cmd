@echo off
REM Launcher Windows para permissions.ps1
REM Uso: permissions.cmd [status|backup|grant-all|revoke]
REM   grant-all: ativa bypassPermissions + allowlist no Claude Code + auto-approve em Cursor/Codex/Gemini/Copilot
REM   status: mostra estado atual sem mudar nada
REM   backup: so faz backup dos settings.json adjacentes
REM   revoke: volta Claude Code pro modo default (com prompts)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0permissions.ps1" %*
