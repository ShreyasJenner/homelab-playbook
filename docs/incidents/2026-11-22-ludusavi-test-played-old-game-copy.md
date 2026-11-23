# The first Ludusavi test played the old copy of the game

- **Date:** 2026-11-22
- **Status:** resolved
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi, on the Omen's Windows; follow-up 52)
- **Runbook:** none (one-off). Moving a game into `C:\Games` is in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops).

## Symptom

The first wrapped-shortcut test seemed to do nothing. After playing, saving and quitting, Ludusavi still had only the backup from before the game was started (`backup-20261123T055005Z`). The newest save in `C:\Games\Hentai Prison\savedata` was from 2026-11-21, and nothing new reached `saves/ludusavi` on homelab. No console window appeared.

## Cause

The game was started from the old Desktop shortcut, `HENPRI - Shortcut.lnk`, not from the new wrapped `Hentai Prison.lnk`. The old one pointed at the copy in `Desktop\Logs\Hentai Prison\hp_fullmaster_20250630\`. Hentai Prison and LeyLine had been **copied** into `C:\Games`, not moved, so both copies and their old shortcuts still worked. The game keeps its saves in its install folder, so the new save (`save0013`, plus updated `saveg.dat` and `system.dat`) went into the old copy, where Ludusavi doesn't look. This is the research note's "the game was started directly" case. The live save in `C:\Games` hadn't changed, so `--ask-downgrade` had nothing to catch at the next wrapped launch.

## Fix

1. A read-only comparison by SHA-256 of the two `savedata` folders found exactly four files that differed. A search of the Desktop, Start menu and taskbar found two shortcuts that still pointed into `Desktop\Logs`: `HENPRI - Shortcut.lnk` and `LeyLine - Shortcut.lnk`.
2. A backup of `C:\Games\Hentai Prison\savedata` went to `C:\Users\alice\fu52-bak-20261122\`, and the old HENPRI shortcut was moved there.
3. The four files were copied into `C:\Games\Hentai Prison\savedata` with their modification times (all `same=True` by hash). `save0013` already existed there as an older save in the same slot, so it was replaced. The older version is in the first Ludusavi backup and in the dated backup.
4. The old copy was renamed `Desktop\Logs\Hentai Prison-OLD-do-not-play`, so it can't be launched by habit. It's deleted once the user is happy.
5. `ludusavi backup --force "Hentai Prison"` made `backup-20261123T060945Z-diff` with the merged save. The wrapped test was then rerun and passed: `save0014` reached homelab in `backup-20261123T061104Z-diff`.

Left as it is at first: LeyLine's old copy and shortcut. LeyLine wasn't set up in Ludusavi yet, and retiring its old copy is part of setting it up. Both were retired on 2026-11-23, when LeyLine was set up ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)). Its saves live in Documents, not in the install folder, so this problem couldn't have happened with it.

Undo for steps 2–4: `Copy-Item "$HOME\fu52-bak-20261122\savedata\*" 'C:\Games\Hentai Prison\savedata' -Force; Rename-Item "$HOME\Desktop\Logs\Hentai Prison-OLD-do-not-play" 'Hentai Prison'; Move-Item "$HOME\fu52-bak-20261122\HENPRI - Shortcut.lnk" "$HOME\Desktop"`.

## Lesson

When a game moves into `C:\Games`, retire the old copy and its shortcuts in the same step. A second working copy is played without Ludusavi, and nothing warns about it.
