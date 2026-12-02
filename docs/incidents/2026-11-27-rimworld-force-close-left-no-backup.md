# A force-closed RimWorld session left no Ludusavi backup

- **Date:** 2026-11-27
- **Status:** resolved
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi)
- **Runbook:** [Restoring an older game save](../runbooks/restoring-an-older-game-save.md); [Ludusavi asks whether to restore or back up older data](../runbooks/ludusavi-downgrade-prompt.md)

## Symptom

The user wanted to replace the save from a RimWorld session played today from the wrapped shortcut with last night's save. `ludusavi backups RimWorld` listed 11 backups. The newest was `backup-20261127T031818Z-diff`, from 2026-11-26 at 19:18:18 local. None was from today's session.

The IDs also looked a day ahead. All three `20261127…` IDs were from the evening of the 26th, local time.

## Cause

- **No backup:** the user force-closed the game. The wrapped shortcut backs up after the game exits, and the force close apparently skipped that step. It isn't known whether the game or the wrapper's console was closed, or how Ludusavi v0.31 handles a game that exits with an error. Source: chat 2026-11-27, Unverified.
- **The dates:** a backup ID is a UTC time (the `Z`). The time in brackets is local, UTC−8.

## Fix

The user restored last night's save with `ludusavi restore --backup backup-20261127T031818Z-diff RimWorld`. That was the newest backup, so the next wrapped launch restores the same save, and no extra backup was needed. Today's session was in no backup, and the user wanted it gone. Whether its same-named autosaves were overwritten wasn't checked.

After a force close, run `ludusavi backup --force "<Game>"` by hand. Do it before you switch laptops or restore.
