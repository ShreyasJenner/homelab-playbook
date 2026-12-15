@echo off
rem Prints how long one VN has been played on both laptops, for a VNDB play-time vote.
rem   Drag the VN's folder onto this file, or double-click it and drag the VN's folder or its Desktop
rem   shortcut into the window, or type its name, or run:  playtime "Symphonic Rain"
rem   One playthrough only:  playtime "Symphonic Rain" -From 2026-12-01 -To 2026-12-31
rem The work is done by activitywatch-vn-time.ps1, which must sit next to this file. It reads the
rem totals files in %USERPROFILE%\playtime, after refreshing this laptop's. Run it as alice.
setlocal
set "SCRIPT=%~dp0activitywatch-vn-time.ps1"
if not "%~1"=="" goto run

set "VN="
set /p "VN=VN folder, shortcut or name (drag it into this window, or type it), then Enter: "
if not defined VN goto done
set "VN=%VN:"=%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" "%VN%"
goto done

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*

:done
echo.
pause
