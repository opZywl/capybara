@echo off
REM Launcher Windows para chats.ps1
REM Uso: chats.cmd            (status: chats locais x backup)
REM      chats.cmd backup      (captura + commit + push, delega pro sync)
REM      chats.cmd restore     (copia capybara-memory -> ~/.claude/projects)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0chats.ps1" %*
