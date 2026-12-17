# Ludusavi asks whether to restore or back up older data

## Symptom

A wrapped game shortcut (`ludusavi wrap … --ask-downgrade --gui`, [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)) shows one of two dialogs. Ludusavi v0.31.0 shows them at different steps, and they mean different things:

| When | Text | Yes does | No does |
|---|---|---|---|
| **At launch**, before the game opens | "The existing backup is **older** than the current data. Restore save data for `<Game>`?" | Copies the backup over same-named live saves, **newer ones included** | Skips the restore. The game starts with what's on disk |
| **At quit**, after the game closes | "The existing backup is **newer** than the current data. Back up save data for `<Game>`?" | Backs up the live saves, which become the newest backup | Skips the backup |

**At launch, answer No until you know why.** The question comes when a live save file is newer than the newest backup. It means the last session ended without a backup, and Yes destroys that session ([2026-12-02](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md)).

How Ludusavi decides (v0.31.0 `src/scan/preview.rs`, read 2026-12-02):
- **At launch:** it asks if the saves differ from the backup and **any** live file is newer than the backup's `when`.
- **At quit:** it asks if the saves differ and **every** file is older than the latest backup's `when`. A deleted save, or a file whose time can't be read, counts as older.

## Check

On the laptop, as the account that plays the game, with the game closed. Answer the dialog first. Normal PowerShell, not elevated, read-only:

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $l = 'C:\Tools\ludusavi\ludusavi.exe'; $g = '<Game>'
  'now UTC: ' + (Get-Date).ToUniversalTime().ToString('s')
  '--- newest backups'
  & $l backups --api $g | Select-String '"when"' | Select-Object -Last 3 | ForEach-Object { $_.Line.Trim() }
  '--- live save files (UTC time, change against the newest backup)'
  $j = & $l backup --preview --api $g | Out-String | ConvertFrom-Json
  $j.games.$g.files.PSObject.Properties | ForEach-Object {
    $t = try { (Get-Item -LiteralPath $_.Name -ErrorAction Stop).LastWriteTimeUtc.ToString('s') } catch { 'missing            ' }
    '{0}  {1,-9}  {2}{3}' -f $t, $_.Value.change, $_.Name, $(if ($_.Value.redirectedPath) { '  [redirected]' })
  } | Sort-Object -Descending
} 2>&1 | Tee-Object "$HOME\paste-out\ludusavi-prompt-check.txt"
```

`<Game>` is the `--name` in the game's shortcut. Compare the newest live file's time with the newest backup's `when`. A live file newer than every backup is a session that was never backed up. `[redirected]` marks a game played from a second account ([Two accounts on a laptop](../services/syncthing.md#two-accounts-on-a-laptop)).

To tell how the last session ended, also look at the game's own log, if it has one. For RimWorld that's `Player.log` and `Player-prev.log` next to `Saves`. A process that ended and a new one that started within a minute of each other is a restart.

## Likely causes

**At launch ("older… restore?"):** the session before ended without a backup.
1. **The game restarted itself.** Wrap follows only the process it started. RimWorld does this after a mod change or its Restart button ([2026-12-02](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md)). The giveaway is a backup a few seconds after one process ends, with the next process starting within the minute.
2. **The backup at quit was declined**, often at the false prompt in cause 5.
3. **The wrap was killed:** a force close of the game or its console window ([2026-11-27](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md)), or Sunshine's Quit App ([2026-11-29](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md)).
4. **The game was started some other way than its wrapped shortcut**, such as an old shortcut or the exe ([2026-11-22](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)).

**At quit ("newer… back up?"):**
5. **The game is played from a second account with a redirect** (`ShreyasJenner` on the Surface). This prompt is false: v0.31.0 reads the times at the redirected alice path, which that account can't open, so it appears after every session that changed anything. Every live file being `[redirected]` and newer than the backup tells it apart. The answer is Yes.
6. **Saves were only deleted**, or the session wrote nothing but a save is missing. The deleted ones show as Removed, and no live file is newer. Yes is safe.
7. **The other laptop's newer backup arrived** while this laptop's live saves are older. That happens when the last launch's restore was skipped, or Syncthing delivered the backup after the launch. The live files are older than the newest backup, and that backup came from the other laptop. **Answer No.** Yes would make the older saves the newest.

## Fix

- **After a session without a backup (causes 1–4),** with the game closed: `C:\Tools\ludusavi\ludusavi.exe backup --force "<Game>"`. The next launch then finds everything `Same`. If a dated copy matters, copy the save folder first.
- **A game that restarts itself, or a second-account game (causes 1 and 5):** wrap it through [`tools/ludusavi-wait-game.ps1`](../../tools/ludusavi-wait-game.ps1) with `--no-backup`. The script waits for every copy of the exe, then backs up with no downgrade question. Shortcut arguments, Start in the game folder:
  ```
  wrap --name "<Game>" --force --ask-downgrade --no-backup --gui -- "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\ludusavi\ludusavi-wait-game.ps1" "<exe>" -Title "<Game>"
  ```
  It logs to `~\ludusavi-wait-game.log`. Since 2026-12-13 it runs one session per game at a time, so a second launch does nothing. Keep it to games played on one laptop. Its backup at quit doesn't ask, so cause 7 isn't caught.
  `addgame -WaitScript "<Game>"` makes this shortcut, and `addgame`, `removegame` and `sunshine-sync-apps.ps1` read it as the game's (since 2026-12-15, follow-up 95).
- **Cause 7:** start the game once from its wrapped shortcut and let it restore the newest backup, but check first that the live saves hold nothing newer you want.
- **A save already overwritten:** if its session was ever backed up, restore that backup ([Restoring an older game save](restoring-an-older-game-save.md)). homelab keeps replaced backup files for 365 days in `.stversions`, and restic keeps nightly snapshots. A session that was never backed up can't be recovered.

## Related incidents

- [2026-12-02: RimWorld's self-restart skipped the backup, and a restore overwrote a colony](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md)
- [2026-11-29: 9-nine stayed invisible after its Sunshine entry was started at the sign-in screen](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md) (Quit App skipped the backup)
- [2026-11-27: a force-closed RimWorld session left no Ludusavi backup](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md)
