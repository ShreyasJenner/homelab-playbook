@echo off
rem Copies a game's setup from homelab's media/games/setups to this laptop, then checks every
rem file's SHA-256 against the server's: double-click it, or run "getsetup" in a terminal, pick a setup by
rem its number or part of its name, then where it goes (Enter for Downloads). Or run:  getsetup leyline
rem   Somewhere else straight away:  getsetup "Symphonic Rain" -Destination D:\Setups
rem A dropped or stopped download resumes when it's run again with the same choices.
rem The work is done by getsetup.ps1, which must sit next to this file.
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0getsetup.ps1" %*
