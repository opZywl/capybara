@echo off
REM Launcher Windows para memoria.ps1
REM Uso: memoria.cmd [status|ligar [endereco]|desligar]
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0memoria.ps1" %*
