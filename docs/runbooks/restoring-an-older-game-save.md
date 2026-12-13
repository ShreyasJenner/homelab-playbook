# Restoring an older game save

## Symptom

You want a game's save from earlier, such as last night's, in place of the current one. For example, a run went badly, or a session should be undone. The wrapped shortcut always restores the newest Ludusavi backup, so an older one has to be restored by hand.

## Check

On the laptop, with the game closed, list the backups:

```powershell
cd C:\Tools\ludusavi
.\ludusavi.exe backups "<Game>"
```

Each line looks like this:

```
"backup-20261127T031818Z-diff"   (2026-11-26T19:18:18)
 └ the ID, in UTC (the Z)         └ the same moment in local time (PST, UTC−8)
```

- **Pick by the time in brackets.** The ID is in UTC, so every backup made after 16:00 local has the next day's date in its ID. On 2026-11-27, the three `20261127…` RimWorld backups were all from the evening of the 26th.
- `-diff` is a differential backup. A line without it is a full backup. Both restore the same way.
- Retention is 2 full and 5 differential backups per game, so the list goes back only a few sessions. For older saves, see Fix steps 4 and 5.
- **Look for a backup of the latest session.** A session that was force-closed may have none ([2026-11-27](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md)). If the live save is newer than every backup, the restore overwrites it, and no other copy exists. If you might want it later, run `.\ludusavi.exe backup --force "<Game>"` first.

## Likely causes

- A run or session the user wants to undo.
- A wrong save was synced over a good one, such as a conflict resolved the wrong way.
- The two laptops diverged: a `mapping.sync-conflict-….yaml` in the game's backup folder. The other laptop's newest backup is then missing from the list, because Ludusavi on this laptop deleted the backup folder its own `mapping.yaml` didn't list. Get it back from `.stversions` (Fix step 4), with the conflict copy as its `mapping.yaml` ([2026-12-12](../incidents/2026-12-12-tsukihime-double-launch-diverged-backups.md)).

## Fix

1. **Preview the restore**, then run it:
   ```powershell
   .\ludusavi.exe restore --backup <BACKUP_ID> --preview "<Game>"   # shows what would change; writes nothing
   .\ludusavi.exe restore --backup <BACKUP_ID> "<Game>"
   ```
   The restore overwrites save files that have the same name. It doesn't delete files missing from the backup, so a save made later under a new name, such as a manual save, stays in the folder.
2. **If the backup you restored isn't the newest one**, back up again right away, so the restored save becomes the newest:
   ```powershell
   .\ludusavi.exe backup --force "<Game>"
   ```
   Otherwise the next wrapped launch restores the newest backup over it. `--ask-downgrade` only asks when the live save is *newer* than the backup. Skip this step if you restored the newest backup, as on [2026-11-27](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md). The extra backups may push the oldest full backup and its diffs out of retention.
3. **Wait until homelab shows as Up to Date** (SyncTrayzor on the Omen, Save sync status on the Surface) before you switch laptops.
4. **A backup already pruned from the list (untested plan):** Syncthing on homelab keeps each file deleted or replaced by a laptop for 365 days, in `/mnt/hdd-4tb/media/games/saves/ludusavi/.stversions/<Game>/`. The archived file names end in `~YYYYMMDD-HHMMSS`. To bring a backup back, you'd copy its `backup-…` folder back into `<Game>/`, along with the `mapping.yaml` from the same time, and strip the suffixes. Do it with the game closed on both laptops, and take a dated copy of `<Game>/` first. Work this out in a session before relying on it.
5. **Older still (untested plan):** restic's nightly snapshots include `media/games/saves`. Restore the game's folder to a scratch location as in [Restoring from backup](restoring-from-backup.md), then use it as in step 4.

## Related incidents

- [2026-11-27: a force-closed RimWorld session left no Ludusavi backup](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md)
- [2026-12-12: a double-clicked Tsukihime launch kept the Omen's mapping.yaml from syncing, and the Surface's Ludusavi deleted the Omen's backup](../incidents/2026-12-12-tsukihime-double-launch-diverged-backups.md)
