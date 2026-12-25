@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0memory-diff.ps1" %*
