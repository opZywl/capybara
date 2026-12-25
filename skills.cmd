@echo off
REM Launcher Windows para skills.ps1
REM Uso: skills.cmd [status|list|install|uninstall|verify|sync-upstream]

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0skills.ps1" %*
