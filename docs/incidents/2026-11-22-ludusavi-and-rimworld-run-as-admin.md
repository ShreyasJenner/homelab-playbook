# Ludusavi and RimWorld were set to run as administrator on the Surface

- **Date:** 2026-11-22
- **Status:** resolved
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi, on the Surface's Windows)
- **Runbook:** none (one-off). The check is in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops).

## Symptom

A dry run of `ludusavi-setup-games.ps1` failed on every Ludusavi call with "The requested operation requires elevation". An hour earlier the same calls had worked without admin.

## Cause

Windows' "Run this program as an administrator" compatibility setting was on for `C:\Tools\ludusavi\ludusavi.exe`, and later for `C:\Games\RimWorld\RimWorldWin64.exe`. Both showed as `RUNASADMIN` values under `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers`. It isn't known how they were set. The tick box in the exe's Properties → Compatibility tab writes these values. Nothing in the setup needs admin:
- `C:\Games` and `C:\GameSaves\ludusavi` give Authenticated Users Modify.
- The other saves are in the user's profile.

The elevated runs left RimWorld's 7 save files, and the 7 files of its first backup, owned by `BUILTIN\Administrators`. Their ACLs still give `alice` full control or Modify, so nothing needed changing.

## Fix

1. The script now starts Ludusavi with `__COMPAT_LAYER=RunAsInvoker`, so a flag like this can't block it again.
2. The user unticked the setting for `ludusavi.exe`.
3. The `RimWorldWin64.exe` value was removed with `Remove-ItemProperty`, after `reg export` of the key to `~\AppCompatFlags-Layers.bak-20261122.reg`. That export was deleted on 2026-12-12, so there's no undo file. The value was still gone then.

Afterwards the key held only an unrelated OneDrive DPI setting.

## Lesson

Leave "Run as administrator" off for Ludusavi and for games. An elevated game makes the wrapped shortcut ask for UAC every time. A game marked admin-only can't be started by a Ludusavi running without admin, because Windows refuses to start a program that needs elevation from one that isn't elevated.
