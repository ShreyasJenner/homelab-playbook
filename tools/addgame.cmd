@echo off
rem Sets up one game for save sync: Ludusavi entry if needed, first backup, wrapped Desktop shortcut,
rem and the old shortcut moved out of the way.
rem   Drag a game folder onto this file, or double-click it and drag the folder into the window,
rem   or run:  addgame RimWorld      addgame "C:\Users\alice\Downloads\Some VN"
rem The work is done by ludusavi-setup-games.ps1, which must sit next to this file.
setlocal
set "SCRIPT=%~dp0ludusavi-setup-games.ps1"
if not "%~1"=="" goto run

set "GAME="
set /p "GAME=Game folder (drag it into this window, or type its name in C:\Games), then Enter: "
if not defined GAME goto end
set "GAME=%GAME:"=%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Apply "%GAME%"
goto end

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Apply %*

:end
echo.
pause
