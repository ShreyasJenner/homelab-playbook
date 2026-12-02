# RimWorld's self-restart skipped the backup, and a restore overwrote a colony

- **Date:** 2026-12-02
- **Status:** resolved (2026-12-02, by a new RimWorld shortcut; the colony's lost play can't be recovered)
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi), RimWorld in `ShreyasJenner` on the Surface
- **Runbook:** [Ludusavi asks whether to restore or back up older data](../runbooks/ludusavi-downgrade-prompt.md)

## Symptom

- **The prompt at quit:** after RimWorld sessions, Ludusavi kept asking "The existing backup is newer than the current data. Back up save data for RimWorld?", right after the user had played.
- **The prompt at launch:** a wrapped launch asked "The existing backup is older than the current data. Restore save data for RimWorld?" The user answered Yes. That overwrote the first colony in the save list with an older backup, and its later play is lost (user, 2026-12-02).
- **A session without a backup:** the first check (`~\rimworld-downgrade-1.txt`, run 21:29 UTC) found the live `Tedquaentdos (Permadeath).rws` written at 21:20:43 UTC, `Different` from the newest backup, `backup-20261202T204419Z-diff` (20:44:19). No backup followed that session.

## Cause

Two separate faults, either of which leaves a session without a backup. The next launch then finds live saves newer than the newest backup, and the restore prompt's Yes overwrites them.

1. **RimWorld restarts itself, and `ludusavi wrap` follows only the first process.** After a mod change or the Restart button, RimWorld starts a new `RimWorldWin64.exe` and exits. Wrap saw the exit, backed up and finished. The process after the restart ran unwrapped.
   - **12:44 local (20:44 UTC):** the first process's log (`Player-prev.log`) ends at 20:44:12. Wrap backed up at 20:44:19. A new RimWorld was running by 20:45:00 (`LastPlayedVersion.txt`), and it played Tedquaentdos until 21:20:43 with no backup. The user confirmed it was RimWorld restarting itself.
   - **The evening before:** `ModsConfig.xml` was written at 06:54:01 UTC, and a backup followed 13 s later at 06:54:14, the same pattern.
2. **Ludusavi v0.31.0's backup-side `--ask-downgrade` check misfires in an account with a redirect.** RimWorld moved to `ShreyasJenner` on 2026-11-26 with the redirect `C:/Users/ShreyasJenner` ↔ `C:/Users/alice`, so backups store its files under alice's path.
   - `ScanInfo::is_downgraded_backup` (`src/scan/preview.rs`) asks the question when the saves differ and **every** file's `effective(scan_key).get_mtime()` is older than the latest backup's `when`. A file whose time can't be read counts as older.
   - `ScannedFile::effective` (`src/scan/saves.rs`) returns the redirected path when there is one. So the check stats `C:\Users\alice\AppData\LocalLow\…`, which doesn't exist and which `ShreyasJenner` can't open (`Access to the path 'C:\Users\alice' is denied`).
   - So every RimWorld session that changed anything ended with that prompt, and No skips the backup. The session played 13:38–13:46 local reproduced it: `Tedquaentdos (Permadeath).rws` was at 21:46:38 UTC, newer than the newest backup (21:31:50), and the prompt still came.
   - The restore-side check reads the live files, so the prompt at launch was correct.

**Made worse by:** the first answer in this session told the user to answer No to "backup is newer", which was right for a newer backup from the other laptop. It was wrong here, where the prompt is false.

Which of the two left the overwritten colony's session without a backup isn't known.

## Ruled out

- **The clock:** the newest backup's `when` was in the past (`2026-12-02T20:44:19Z` against `now UTC: 2026-12-02T21:29:00`). The System log's clock changes since 2026-11-28 are 0–2 ms syncs. The large ones (2026-11-25 to 11-28) only catch the clock up after sleep.
- **Another writer:** every backup folder is owned by `laptop-3\ShreyasJenner`. RimWorld is played only on the Surface.
- **An unwrapped shortcut:** the only shortcut that starts RimWorld, taskbar pins included, is `Desktop\RimWorld.lnk`, and it was wrapped (`~\rimworld-downgrade-3.txt`).
- **A crash:** there were no application errors that day, and the last RimWorld crash folder is from 2026-11-30.

Source for the Ludusavi code: the `v0.31.0` tag on GitHub (`src/cli.rs`, `src/scan/preview.rs`, `src/scan/saves.rs`), read 2026-12-02. `master` has the same logic. No upstream issue mentions it.

## Fix

- **Saves first:** a dated copy of `Saves` went to `~\rimworld-saves-20261202` (10 files). `ludusavi backup --force RimWorld` then made `backup-20261202T213150Z-diff`, and the preview showed all 18 files `Same` (`~\rimworld-downgrade-2.txt`).
- **New script, [`tools/ludusavi-wait-game.ps1`](../../tools/ludusavi-wait-game.ps1):** it runs under wrap in place of the game.
  - It starts the exe, then returns only once no process with that path has been seen for 15 s, so a restart stays in one session.
  - With `-Title`, it then runs `ludusavi backup --force <Title>`, which asks no downgrade question.
  - It appends to `~\ludusavi-wait-game.log`.
  - It was copied to `C:\Tools\ludusavi\`, and the hashes match.
- **`Desktop\RimWorld.lnk`** now runs `wrap --name "RimWorld" --force --ask-downgrade --no-backup --gui -- "…\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\ludusavi\ludusavi-wait-game.ps1" "C:\Games\RimWorld\RimWorldWin64.exe" -Title "RimWorld"` (`~\rimworld-downgrade-6.txt`).
  - The restore at launch keeps `--ask-downgrade`, and the backup at quit has no prompt.
  - The previous shortcuts are `~\RimWorld.lnk.bak-20261202` (the original) and `~\RimWorld.lnk.bak-20261202-2` (the script without `--no-backup`).
  - Undo: copy `~\RimWorld.lnk.bak-20261202` back to the Desktop, and delete `C:\Tools\ludusavi\ludusavi-wait-game.ps1`.
- **Test (14:10–14:29 local):** a launch from the shortcut, a mod change that restarted RimWorld (`ModsConfig.xml` at 14:12:30, the new process by 14:13:04), play, then a quit at 14:28:46.
  - No dialog appeared.
  - The log has one `start` at 14:10:02, `no RimWorldWin64.exe for 15 s` at 14:29:03, and `backup "RimWorld" exit 0` at 14:29:04.
  - `backup-20261202T222904Z-diff` was made, and the preview showed all 18 files `Same`.
- **Not recovered:** the overwritten colony's later play was never in a backup, so homelab's `.stversions` and restic never had it.

## Lesson

- In `ShreyasJenner`, "The existing backup is newer than the current data" after a session is always false, because of the redirect. Use the new shortcut, so the prompt doesn't appear at all.
- At launch, answer **No** to "The existing backup is older than the current data". Then find out why the last session has no backup.
