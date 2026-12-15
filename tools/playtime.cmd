@echo off
rem Lists the games with their play time on both laptops, for VNDB play-time votes, and shows one
rem game's time in detail: double-click it (Desktop\Play time.lnk), or run "playtime" in a terminal,
rem and pick a game by its number or part of its name. Or run:  playtime "Symphonic Rain"
rem   One playthrough only:  playtime -From 2026-12-01 -To 2026-12-31   (with or without a name)
rem The work is done by activitywatch-vn-time.ps1, which must sit next to this file. It reads the
rem totals files in %USERPROFILE%\playtime, after refreshing this laptop's. Run it as alice.
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0activitywatch-vn-time.ps1" %*
