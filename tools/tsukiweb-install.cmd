@echo off
rem Installs the offline Tsukihime package for this account (see install.ps1). Double-click it.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
pause
