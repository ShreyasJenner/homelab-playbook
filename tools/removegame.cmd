@echo off
rem Removes one game from this laptop and keeps its saves: the counterpart of addgame.cmd.
rem   Drag the game's folder onto this file, or double-click it and drag the game's folder or its
rem   Desktop shortcut into the window, or run:  removegame "Hentai Prison"
rem The work is done by ludusavi-remove-game.ps1, which must sit next to this file (with
rem sunshine-sync-apps.ps1, for the game's Sunshine app). It backs up the saves first, stops if it
rem can't show they're backed up, and asks you to type "delete" before it removes anything.
rem The backups in C:\GameSaves\ludusavi are never touched: reinstall in C:\Games\<same name>,
rem run addgame, and the first launch restores them.
setlocal
set "SCRIPT=%~dp0ludusavi-remove-game.ps1"
if not "%~1"=="" goto run

set "GAME="
set /p "GAME=Game folder or shortcut (drag it into this window, or type its name in C:\Games), then Enter: "
if not defined GAME goto done
set "GAME=%GAME:"=%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Apply "%GAME%"
goto done

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Apply %*

:done
echo.
pause
