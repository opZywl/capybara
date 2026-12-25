@echo off
REM Launcher Windows para doctor.ps1
REM Uso: doctor.cmd [--ci] [--strict]

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0doctor.ps1" %*
