# LeyLine hung at a black screen on the Surface, then showed garbled text

- **Date:** 2026-11-23
- **Status:** resolved (2026-11-23)
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi, on the Surface's Windows)
- **Runbook:** [A VN's picture is wrong on the Surface's panel](../runbooks/vn-display-wrong-on-surface.md) (since 2026-11-30, when Symphonic Rain had a second scaling problem). The settings are in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops), under the Surface's LeyLine entry.

## Symptom

LeyLine (A Clockwork Ley-Line: The Borderline of Dusk) was set up on the Surface with `ludusavi-setup-games.ps1`. Its first wrapped launch restored the Omen's saves (23 files, matching the backup), opened the game window, and stayed black. `LeyLine.exe` kept "Responding" while it used about one CPU core (2.8 CPU-seconds in 3 s), and nothing happened after that. No error was logged.

After the first fix, the game reached its menu and loaded a save, but every line of text started with a "g" and looked slightly garbled (user).

## Cause

1. **Display scaling (the black screen).** The Surface's screen is 2256×1504 at 200%, so `LeyLine.exe`, which doesn't handle display scaling, sees a 1128×752 screen. The `config.dat` restored from the Omen asks for a 1280×720 window. Windows shrank the window to fit (1148×759 outer), and the game's Direct3D 9 renderer looped with an empty screen. Started with `__COMPAT_LAYER=HighDpiAware`, the same game reached its menu and used about 15% of a core.
2. **Locale (the garbled text).** The engine needs a Japanese code page (932). The Surface's system locale was `en-US` (code page 1252). The game folder bundles Locale Emulator (`LEProc.exe`, `LEConfig.xml` with a "Run in Japanese" `ja-JP` profile), and `leylinelauncher.exe` only runs `leproc.exe LeyLine.exe`. On this Windows (26H2, build 26300.9974), `LEProc.exe -runas <guid> LeyLine.exe` started the game without injecting it: `LocaleEmulator.dll` and `LoaderDll.dll` weren't among its modules (listed from 32-bit PowerShell). Defender had no detections. The Locale Emulator project was archived in 2022, and no documented fix for recent builds was found.

Ruled out:
- **Missing decoders:** the 32-bit DirectShow decoders (`msmpeg2vdec`, `quartz`, `wmvdecod`, `evr`) are present.
- **Ludusavi:** the restore matched the backup.

The Omen avoids the text problem because its system locale is Japanese (Source: user, 2026-11-23; not checked on the Omen). That's also why `LeyLine.exe` runs there without Locale Emulator. Why the Omen has no DPI problem (a larger logical screen, presumably) wasn't checked.

## Fix

1. Closed the hung game. Ludusavi's after-game backup found nothing new.
2. The save folder was copied to `~\leyline-save-bak-20261123\` before any unwrapped test. The copy was deleted on 2026-12-12, when Ludusavi held 5 backups of the game.
3. **DPI:** `~ HIGHDPIAWARE` was set for `C:\Games\A Clockwork Ley-Line The Borderline of Dusk\LeyLine.exe` under `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers`. The key was exported to `~\AppCompatFlags-Layers.bak-20261123.reg` first, and the export was deleted on 2026-12-12. Undo without it: `Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' -Name 'C:\Games\A Clockwork Ley-Line The Borderline of Dusk\LeyLine.exe'`.
4. **Saves:** the test runs went around Ludusavi, and quitting the game changed `config.dat`, `save998.dat` and `system.dat`. Those three were moved to `~\leyline-save-testrun-20261123\` (deleted on 2026-12-12), and the pre-test copies were put back. Contents and times matched again, and Ludusavi's preview showed `Same`.
5. **Locale:** the system locale was set to Japanese with `Set-WinSystemLocale -SystemLocale ja-JP` from an elevated prompt (user's choice over Locale Remulator). The registry then showed `Nls\Language Default = 0411` and `ACP = 932`, effective after a restart. Undo: `Set-WinSystemLocale -SystemLocale en-US` from an admin PowerShell, then restart. Side effect: every non-Unicode program now uses code page 932, so some show `¥` for `\`.

6. **Checked after the restart (2026-11-23):**
   - `Get-WinSystemLocale` showed `ja-JP` (ACP 932), and the `HIGHDPIAWARE` value was still set.
   - LeyLine, started from its wrapped shortcut, showed correct text (user).
   - When it quit, Ludusavi made `backup-20261123T084045Z-diff`.
   - Syncthing's REST API (`/rest/db/completion`, API key read from `config.xml` and not printed) showed homelab connected and at 100% for `ludusavi`, with no conflict files.

## Lesson

A game that works on one laptop can still fail on the other because of the display, not the saves. A game that doesn't handle display scaling needs `HIGHDPIAWARE` on the Surface's 200% screen. A Japanese-engine VN that bundles Locale Emulator needs a Japanese code page, and Locale Emulator doesn't inject on this Windows build.
