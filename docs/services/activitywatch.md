# ActivityWatch

```
Status:     live (the Surface since 2026-11-30, the Omen since 2026-12-15)
Host:       both laptops' Windows: surface (laptop-3) and the Omen (DESKTOP-PC), account alice only on each; not homelab
Exposure:   local only: 127.0.0.1:5600 on each laptop, not reachable from the tailnet
URL:        http://localhost:5600 (on each laptop itself)
Config:     %LOCALAPPDATA%\activitywatch\activitywatch\<component>\ (alice's; config, data and Logs\); totals script in %LOCALAPPDATA%\PlayTotals\
Depends on: Syncthing (the playtime folder, for the totals' backup)
Verified:   2026-11-30; 2026-12-15 (the Surface: title filter, 600 s idle timeout, daily totals CSV on homelab; the Omen: installed with the same, follow-up 94)
```

## What it's for

Counting how long each visual novel has been played on [the Surface](../hosts/surface.md) and, since 2026-12-15, on the Omen. It records which window is in front and whether anyone is at the keyboard, so the totals are active time per program (`SR_En.exe` for Symphonic Rain, and so on), with idle time left out. Sessions streamed to the iPhone through [Sunshine](sunshine.md) count too. The totals are for the user's play-time votes on VNDB, which may come months or years after a VN was played. So the history has to last. Since 2026-12-15 each laptop writes a daily per-day totals file, with no window titles, which goes to homelab through [Syncthing](syncthing.md) and into the nightly backup (follow-ups 93 and 94, [below](#the-totals-file)).

## Why this one

Chosen on 2026-11-30 from five options, as the easiest to set up. Ranked from easiest to hardest, the others were:
- **Playnite:** counts time only for launches that go through Playnite, so the wrapped Desktop shortcuts and Sunshine's apps would have to be repointed. It also counts idle time.
- **VN tools** (LunaTranslator, exSTATic): only worth it if already in use.
- **Logging sessions from the `ludusavi wrap` shortcuts:** one log shared by both laptops through [Syncthing](syncthing.md), but `ludusavi-setup-games.ps1` and `sunshine-sync-apps.ps1` would have to change.
- **Windows process auditing** (events 4688/4689): noisy, and the Security log overwrites old entries.

ActivityWatch needs nothing per game, sees every launch path, and leaves out idle time. In exchange it keeps separate totals on each laptop, and it records every window title, not only VNs.

How to back up the totals, and how to keep titles out, was researched on 2026-12-02 in [Recording and backing up VN play time](../research/activitywatch-play-time-backup.md). That note also re-checked the alternatives, ManicTime included, and VNDB's length-vote form. It kept ActivityWatch, adding a title filter and a daily per-day totals CSV: on the Surface (follow-up 93) and the Omen (follow-up 94), both since 2026-12-15.

## How it's set up

- **Install:** `winget install --id ActivityWatch.ActivityWatch -e --interactive`, v0.14.3. It's the Inno Setup installer from the project's GitHub release, and winget verified its hash. It installs for alice alone, under `%LOCALAPPDATA%\Programs\ActivityWatch`, and doesn't need elevation.
- **Processes:** `aw-qt` (tray), `aw-server` (the Python server, on `127.0.0.1:5600` only), `aw-watcher-window` and `aw-watcher-afk`. Buckets: `aw-watcher-window_laptop-3` and `aw-watcher-afk_laptop-3`. All verified 2026-11-30.
- **Autostart:** `ActivityWatch.lnk` in alice's Startup folder, pointing to `aw-qt.exe`. Task Manager has no entry that disables it, so it runs at each of alice's sign-ins. It doesn't run for ShreyasJenner, so time played in that account (RimWorld, for example) isn't counted.
- **Data:** under `%LOCALAPPDATA%\activitywatch\activitywatch\aw-server`, not backed up itself. On 2026-12-02, after three days, the `aw-server` folder was 0.1 MB and the full export (`/api/0/export`) 37 KB; on 2026-12-14, after 15 days with titles, the export was 990 KB. The record that's kept is the [totals file](#the-totals-file), which is on homelab. Losing the database loses the per-window detail, not the totals, the games or their saves. After an ActivityWatch upgrade, run the lifetime block below once to check that old totals are still there.
  - **One export, as the undo for the title filter:** `C:\Users\alice\aw-export-laptop-3-20261214.json` (989,870 bytes, 2026-12-14 23:44), on the Surface's disk only and never synced, because it holds every window title from before the filter. No series of exports is kept.
- **No window titles stored, since 2026-12-14 23:44** (follow-up 93). Two `privacy_filter` rules at the end of `aw-watcher-window\aw-watcher-window.toml` run inside the watcher, before anything reaches aw-server ([research](../research/activitywatch-play-time-backup.md#1-filter-titles-at-the-watcher-both-laptops)):

  ```toml
  [[aw-watcher-window.privacy_filter]]
  pattern     = "^Tsukihime( \u2014 Mozilla Firefox)?$"
  action      = "redact"
  replacement = "Tsukihime"

  [[aw-watcher-window.privacy_filter]]
  pattern     = "^(?!Tsukihime$)"
  action      = "redact"
  replacement = "excluded"
  ```

  - Tsukihime's window, in its own Firefox profile, is titled `Tsukihime — Mozilla Firefox` with an em dash (U+2014), read on 2026-12-14. The first rule turns it into the label `Tsukihime`, so it can be counted without the Firefox web watcher. The second turns every other title into `excluded`. Rules are Python regexes matched with `re.search`, case-sensitive, in order, each seeing the value the one before wrote ([privacy_filter.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/privacy_filter.py)). `\u2014` is a TOML escape, so the file stays ASCII.
  - **Checked 2026-12-14:** after the restart, 20 window events read `excluded` (Code, explorer, firefox, LeyLine, node, WindowsTerminal), 1 read `Tsukihime` (firefox.exe, 1.4 min), and none had any other title. The watcher's log had no `skipped` line. A bad rule is skipped with an ERROR line ending in `rule skipped`, and titles would then leak, so check the log after editing the rules or upgrading ActivityWatch.
  - To add another browser-based VN: one more rule for its title, and widen the second rule to `^(?!(Tsukihime|Other)$)`.
  - The 15 days before the filter (2026-11-30 to 2026-12-14) still have their titles in the local database.
  - Backup: `aw-watcher-window.toml.bak-20261214` beside the file.
- **Idle:** you count as AFK after **600 s** with no keyboard or mouse input, since 2026-12-14 (follow-up 93; `timeout = 600` under `[aw-watcher-afk]` in `aw-watcher-afk\aw-watcher-afk.toml`, backup `aw-watcher-afk.toml.bak-20261214`). Until then it was the upstream default, 180 s. When the timeout fires, the AFK period is dated back to the last input ([research](../research/activitywatch-play-time-backup.md#auto-advance-and-the-idle-timeout)). So an auto-advance stretch of up to 10 minutes without a click counts in full, and a longer one counts nothing. A walk-away with a VN in front counts the same way. Write "idle over 10 min excluded" in a VNDB vote's notes. The watcher's log doesn't print the timeout, so that the new value took effect is Unverified (a 4–5 minute idle with a VN in front, then the totals block, would show it). Taps and clicks from the phone over Sunshine count as input. A session on the panel and one over Sunshine both counted in full on 2026-11-30: Symphonic Rain was in front for 6.2 min and active the whole time.
- **Not installed:** the Firefox web watcher. The title rule above stands in for it.
- **The Omen** (2026-12-15, follow-up 94, as alice, not elevated; verified): set up the same way as the Surface, from the same blocks (`~\fu94-1.txt` … `~\fu94-9.txt` on the Omen).
  - **Install:** the same winget command, v0.14.3, hash verified by winget. winget printed "The installer will request to run as administrator. Expect a prompt", but no UAC prompt appeared (user): the uninstall entry is in HKCU, the install in `C:\Users\alice\AppData\Local\Programs\ActivityWatch\`, nothing under Program Files. The installer added `ActivityWatch.lnk` to alice's Startup folder. aw-server listens on `127.0.0.1:5600` only.
  - **Buckets:** `aw-watcher-window_DESKTOP-PC` and `aw-watcher-afk_DESKTOP-PC`. The host name is the Windows computer name in capitals, not Tailscale's `desktop-pc`.
  - **Tsukihime's title** on the Omen is the Surface's, `Tsukihime — Mozilla Firefox` (U+2014), read from Firefox's window before the install.
  - **Title filter and idle timeout:** the same two rules and `timeout = 600`, added to the default files at 00:40 on 2026-12-15, with `.bak-20261215` backups. ActivityWatch was restarted by stopping its four processes. After the restart, 19 window events read `excluded` (Code, WindowsTerminal, explorer, firefox), 1 read `Tsukihime`, none other, and the log had no `rule skipped`. Titles from the first 2 minutes after the install (00:38 to 00:40) are in the local database only. No export was taken: on a fresh install it would only have been a file of titles, and the `.toml` backups are the undo.
  - **Totals:** `totals-DESKTOP-PC.csv`, from the same script and task ([below](#the-totals-file)).
- **Uninstall:** `winget uninstall --id ActivityWatch.ActivityWatch -e`. Then delete `%LOCALAPPDATA%\activitywatch` to remove the history.

### The totals file

Since 2026-12-15 (follow-up 93), `C:\Users\alice\playtime\totals-laptop-3.csv` holds active minutes per local day and per exe, from 2026-11-30 on. It's in the Syncthing folder `playtime`, so it's also on homelab at `/mnt/hdd-4tb/media/games/saves/playtime` (staggered versions for 365 days) and in restic's nightly `media/games/saves` path ([Syncthing](syncthing.md#how-its-set-up)). Verified in the media snapshot `a75a9f9b` of 2026-12-15 02:36, which holds both totals files (`~/playtime-pre-2.txt` on homelab). The Omen's `totals-DESKTOP-PC.csv` sits beside it, since 2026-12-15 (follow-up 94).

```
date,host,exe,vn,minutes
"2026-11-30","laptop-3","SR_En.exe","Symphonic Rain","6.2"
```

- **Columns:** `date` is the local day, midnight to midnight. `exe` is ActivityWatch's `app`: every program, not only VNs, but no titles. `vn` is the `C:\Games\<Title>` folder holding a file with that exe name when exactly one does, `Tsukihime` for Tsukihime's window, or the label an older row already gave the exe; otherwise empty. `minutes` is active (not-AFK) time, to 0.1.
- **The script:** [`tools/activitywatch-play-totals.ps1`](../../tools/activitywatch-play-totals.ps1), installed as `%LOCALAPPDATA%\PlayTotals\Write-PlayTotals.ps1` (SHA-256 `EB0A02B0290D…`, the repo's on 2026-12-15). It's in alice's profile, not in `C:\Tools`, because `C:\Tools` gives Authenticated Users Modify, and the second account could then change a script that runs as alice.
  - Each run keeps the rows before (newest date − 3 days) and recomputes from there to today. It reads the buckets named after the host exactly. A recomputed day that comes back empty keeps its old rows. It writes the new file to `%TEMP%` and swaps it in with `[IO.File]::Replace`, only when the content changed. `-Print -NoWrite` prints what it would write.
  - It logs one line per run to `%LOCALAPPDATA%\PlayTotals\play-totals.log` (`written: …`, `unchanged: …` or `FAILED: …`), keeping the last 200.
- **The task** `\ActivityWatch totals`, registered as alice without elevation on 2026-12-15 (`Interactive`, `Limited`): 10 minutes after alice signs in, and daily at 12:00, with "run as soon as possible after a missed start", on battery too, 10-minute limit. It runs `conhost.exe --headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "…\Write-PlayTotals.ps1"`, so no console window flashes over a VN. **`conhost` doesn't pass the exit code on, so the task's `LastTaskResult` is always 0: read the log** ([incident](../incidents/2026-12-15-play-totals-task-failed-silently.md)).
- **First run, 2026-12-15:** 101 rows, 2026-11-30 to 2026-12-15. A dry run checked first: per exe, the per-day rows added up matched one whole-range query within 0.2 min (rounding), and `SR_En.exe` on 2026-11-30 was 6.2 min, as tested on 2026-11-30. Pre-filter Tsukihime time (2026-12-12 and 13) got its label from the real title. `Game.exe` (188 min) and `MassageShop.exe` (8 min) have no `vn`, because neither exe is in a `C:\Games` folder. They aren't games whose time is wanted, so that's correct (user, 2026-12-15).
- **On homelab, 2026-12-15:** `totals-laptop-3.csv`, 5,460 bytes, 102 lines (header and 101 rows), owned by `alice`. `.stversions` kept the version the 00:22 run replaced, `totals-laptop-3~20261215-082223.csv` (`~/fu93-13.txt`).
- **On the Omen, 2026-12-15** (follow-up 94; verified):
  - **Script:** installed from the Omen's clone of this repo with CRs stripped, the same SHA-256 `EB0A02B0290D…` as the Surface's. `%LOCALAPPDATA%\PlayTotals` has only SYSTEM, Administrators and alice, so `guest` can't change it.
  - **Dry run** (`-Since 2026-12-15 -Print -NoWrite`): 5 rows, no log written. `firefox.exe` split into `Tsukihime` (0.6 min) and an empty `vn` for the `excluded` windows. Tsukihime's folder there, `C:\Games\tsukiweb-public`, holds no `firefox.exe`, so Firefox gets no folder label.
  - **First run, by hand:** `totals-DESKTOP-PC.csv`, 5 rows, 318 bytes.
  - **Task:** registered the same way, without elevation (`Interactive`, `Limited`, logon trigger with `PT10M` delay, daily 12:00, `StartWhenAvailable`, on battery, `PT10M` limit). One run logged `unchanged`. No temp file left. The `Replace` path first ran at 01:09, from `playtime`'s refresh (`written` over the existing file).
  - **Sync:** `playtime` idle with 2 files and homelab at 100%. On homelab, `totals-DESKTOP-PC.csv` is 318 bytes, the same rows (`~/fu94-8.txt`).
  - **The read block below adds both files:** `Tsukihime: 0h 20m on 4 days, 2026-12-12 to 2026-12-15, from DESKTOP-PC + laptop-3` (`~\fu94-9.txt`).
  - **On the Surface:** `totals-DESKTOP-PC.csv`, 318 bytes, arrived at 00:46 on 2026-12-15, the same size as on the Omen (`~\playtime-pre-1.txt` on both laptops).
- **Check:** `Get-Content "$env:LOCALAPPDATA\PlayTotals\play-totals.log" -Tail 5`, and on homelab `ls -l /mnt/hdd-4tb/media/games/saves/playtime`.
- **Undo:** `Unregister-ScheduledTask -TaskName 'ActivityWatch totals' -Confirm:$false`, then delete `%LOCALAPPDATA%\PlayTotals`. The CSV can stay. The `playtime` folder's undo is on the [Syncthing page](syncthing.md#how-its-set-up).

**A VN's total from both laptops' files**, for a VNDB vote. Read-only, as alice. Set `$vn` to the `vn` column's value, and narrow `$from` and `$to` to one playthrough. Tested 2026-12-15: `A Clockwork Ley-Line The Borderline of Dusk: 0h 36m on 3 days, 2026-12-13 to 2026-12-15, from laptop-3`.

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $vn = 'Symphonic Rain'; $from = '2026-11-01'; $to = '2099-12-31'
  $rows = @(Get-ChildItem "$HOME\playtime\totals-*.csv" | ForEach-Object { Import-Csv -LiteralPath $_.FullName } | Where-Object { $_.vn -eq $vn -and $_.date -ge $from -and $_.date -le $to })
  if ($rows.Count -eq 0) { "no rows for $vn"; return }
  $t = [int][math]::Round(($rows | ForEach-Object { [double]::Parse($_.minutes, [Globalization.CultureInfo]::InvariantCulture) } | Measure-Object -Sum).Sum)
  $d = @($rows | ForEach-Object { $_.date } | Sort-Object -Unique)
  '{0}: {1}h {2:00}m on {3} days, {4} to {5}, from {6}' -f $vn, [math]::Floor($t / 60), ($t % 60), $d.Count, $d[0], $d[-1], ((@($rows | ForEach-Object { $_.host }) | Sort-Object -Unique) -join ' + ')
} 2>&1 | Tee-Object "$HOME\paste-out\playtime-total.txt"
```

### `playtime`: the games and their time, both laptops

[`tools/playtime.cmd`](../../tools/playtime.cmd) and [`tools/activitywatch-vn-time.ps1`](../../tools/activitywatch-vn-time.ps1) do what the read block above does, for any game picked from a list (2026-12-15). Run it as alice, on either laptop:
- **Double-click** `Desktop\Play time.lnk`, or run `playtime` in a terminal. It shows two numbered lists, each game with its total and the last day it was played:
  - **On this laptop:** the folders in `C:\Games`;
  - **Not on this laptop (time recorded):** games in the totals files whose folder isn't here, removed or only ever on the other laptop.
- **Pick a game** by typing its number, or a part of its name. You get its time by exe, by laptop and in total. Enter on its own goes back to the list, and quits from the list.
- **One game straight away,** in a terminal: `playtime leyline`.
- **One playthrough only:** add `-From 2026-12-01 -To 2026-12-31`, with or without a name. Both days count, and the list's totals use the same dates.
- **Desktop shortcut:** `Desktop\Play time.lnk` on both laptops, alice only, made 2026-12-15 (`~\playtime-desktop.txt`). It points at `C:\Tools\ludusavi\playtime.cmd`, Start in `C:\Tools\ludusavi`, with the `shell32.dll,20` clock icon. Undo: delete it.

Names:
- **A game is its `C:\Games\<Title>` folder,** as in the totals files' `vn` column. Its rows keep that name after `removegame` deletes the folder, so a removed game stays in the second list.
- **Part of a name** works when it fits one game only. Matching ignores case and anything that isn't a letter or digit, so `leyline` finds `A Clockwork Ley-Line The Borderline of Dusk`.
- **Tsukihime:** its folder `tsukiweb-public` is listed as `Tsukihime`, the totals script's label for its window. Rows labelled `tsukiweb-public` are the game's local `node.exe` server (0.1 min on 2026-12-15), not play.

What it does:
1. Runs this laptop's `%LOCALAPPDATA%\PlayTotals\Write-PlayTotals.ps1` once, so play up to now is in the file. That's the task's own run: it writes only when something changed. `-NoRefresh` skips it.
2. Reads every `~\playtime\totals-*.csv`. It never reads a Syncthing conflict copy, and names any it finds.
3. Prints each file's last change time. The other laptop's file is as new as its last run: 10 minutes after sign-in, or 12:00.
4. For a game: its time by exe, by laptop, and as a total in VNDB's hours and minutes, with the number of days and the first and last date.
5. Then **time not counted**: rows whose exe is one of the game folder's exe names but carry another label or none. That happens when two folders hold the same exe name (`game.exe`), or the exe ran from elsewhere. Add it by hand if it's this game's.

It changes nothing else. The tool lives in `C:\Tools\ludusavi`, like `removegame`. It's on alice's PATH, and alice runs it by hand, so it's no more exposed there than `addgame`. The script it runs stays in alice's profile.

**Until 2026-12-15 it took a dragged folder or shortcut** instead of the list, the way `addgame` and `removegame` do. The list replaced that at the user's request. Anything dropped on it now just opens the list.

**Installed on the Surface, 2026-12-15** (the drag-and-drop version): both files were copied from the repo to `C:\Tools\ludusavi`, where neither was before. Their hashes match the repo's: `playtime.cmd` `4AFE4732888E…`, `activitywatch-vn-time.ps1` `203C6DA007BC…` (`~\playtime-install-1.txt`). The first real run, `playtime Tsukihime`, refreshed the file (`written`, 01:02) and printed `0h 20m active, on 4 days, 2026-12-12 to 2026-12-15`: 0h 01m on the Omen, 0h 19m on the Surface (`~\playtime-install-2.txt`). Undo: `Remove-Item C:\Tools\ludusavi\playtime.cmd, C:\Tools\ludusavi\activitywatch-vn-time.ps1`.

**Installed on the Omen, 2026-12-15** (the drag-and-drop version): the same two files, copied from the Omen's clone at `046731e`, where neither was before. Each matches its clone (`5120A655EB16…`, `A21EBFD2BE4E…`); they differ from the Surface's hashes only in line endings (`~\playtime-omen-2.txt`). `playtime Tsukihime` refreshed the Omen's file (`written`, 01:09) and printed the Surface's result: `0h 20m active, on 4 days` (`~\playtime-omen-3.txt`). Same undo.

**The list version, installed 2026-12-15 on both laptops,** from `7da7ee6`, over the drag-and-drop version:
- **Backups:** `playtime.cmd.bak-20261215` and `activitywatch-vn-time.ps1.bak-20261215` beside the files.
- **Undo:** `Copy-Item C:\Tools\ludusavi\playtime.cmd.bak-20261215 C:\Tools\ludusavi\playtime.cmd -Force`, and the same for `activitywatch-vn-time.ps1`.
- **The Surface:** both match the repo's (`495A3379F6CD…`, `ACC94E18BEC7…`), and the backups are the previous version's hashes (`~\playtime-menu-install.txt`).
- **The Omen:** `08129E4E4298…` and `D1414B66C70C…`: the same files with CRLF line endings, checked against `7da7ee6` converted to CRLF. The Surface's copies have LF.

**Tested 2026-12-15 on the Surface:**
- **The menu,** with answers piped in, on a scratch copy of the files plus a removed game's row: a number, `ley`, a number not in the list, an unknown name, and Enter to quit. The removed game showed in the second list.
- **Through `playtime.cmd`** with no arguments: refreshed the real file (`written`, 01:19), listed the five games in `C:\Games`, and `5` gave Tsukihime's `0h 20m on 4 days` (Omen 0h 01m, Surface 0h 19m).
- **One game:** `Symphonic Rain` as two unquoted words, and the removed game with `-From`.
- **Dates:** `-From` on the list.
- **Errors:** a bad date, and a part of several names.
- **A dropped folder:** opened the list with a note.

### Reading the totals

The dashboard at `http://localhost:5600` shows them. The block below prints today's active minutes per program, plus Firefox windows whose title matches `tsuki` or `localhost`: since the title filter that's the `Tsukihime` label, and before it the real titles. Read-only, as alice. For another period, change `$s` and `$e`.

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $s = (Get-Date).Date.ToString('yyyy-MM-ddTHH:mm:sszzz'); $e = (Get-Date).Date.AddDays(1).ToString('yyyy-MM-ddTHH:mm:sszzz')
  function Get-AwTotals([string]$keys) {
    $q = @(
      'afk = flood(query_bucket(find_bucket("aw-watcher-afk_")));',
      'win = flood(query_bucket(find_bucket("aw-watcher-window_")));',
      'win = filter_period_intersect(win, filter_keyvals(afk, "status", ["not-afk"]));',
      "RETURN = sort_by_duration(merge_events_by_keys(win, [$keys]));"
    )
    $body = @{ timeperiods = @("$s/$e"); query = $q } | ConvertTo-Json -Depth 4
    $r = Invoke-RestMethod -Method Post -Uri http://127.0.0.1:5600/api/0/query/ -ContentType 'application/json' -Body $body
    $r | ForEach-Object { $_ } | ForEach-Object { $_ } | Where-Object { $null -ne $_.duration }
  }
  "== active minutes by app =="
  Get-AwTotals '"app"' | Select-Object -First 15 | ForEach-Object { '{0,7:N1}  {1}' -f ($_.duration/60), $_.data.app }
  "== Firefox windows matching tsuki/localhost =="
  Get-AwTotals '"app", "title"' | Where-Object { $_.data.app -match 'firefox' -and $_.data.title -match 'tsuki|localhost' } | ForEach-Object { '{0,7:N1}  {1}' -f ($_.duration/60), $_.data.title }
} 2>&1 | Tee-Object "$HOME\paste-out\aw-totals.txt"
```

### One VN's lifetime total (for VNDB)

Active time for one exe since the install, with the number of days played and the first and last day. Read-only, as alice. Set `$app` to the VN's exe, as in the totals above. To vote on a single run, narrow `$s` and `$e` to that run, so rereads aren't counted. Tested 2026-11-30: `SR_En.exe: 0h 06m active, on 1 days, 2026-11-30 to 2026-11-30`.

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $app = 'SR_En.exe'
  $s = '2026-11-01T00:00:00+00:00'; $e = (Get-Date).AddDays(1).ToString('yyyy-MM-ddTHH:mm:sszzz')
  function Invoke-AwQuery([string[]]$q) {
    $body = @{ timeperiods = @("$s/$e"); query = $q } | ConvertTo-Json -Depth 4
    $r = Invoke-RestMethod -Method Post -Uri http://127.0.0.1:5600/api/0/query/ -ContentType 'application/json' -Body $body
    $r | ForEach-Object { $_ } | ForEach-Object { $_ } | Where-Object { $null -ne $_.duration }
  }
  $ev = @(Invoke-AwQuery @(
    'afk = flood(query_bucket(find_bucket("aw-watcher-afk_")));',
    'win = flood(query_bucket(find_bucket("aw-watcher-window_")));',
    ('win = filter_keyvals(win, "app", ["{0}"]);' -f $app),
    'win = filter_period_intersect(win, filter_keyvals(afk, "status", ["not-afk"]));',
    'RETURN = sort_by_timestamp(win);'))
  if ($ev.Count -eq 0) { "no $app events"; return }
  $t = [int][math]::Round(($ev | Measure-Object duration -Sum).Sum / 60)
  $days = @($ev | ForEach-Object { [DateTimeOffset]::Parse($_.timestamp).LocalDateTime.Date } | Sort-Object -Unique)
  "{0}: {1}h {2:00}m active, on {3} days, {4:yyyy-MM-dd} to {5:yyyy-MM-dd}" -f $app, [math]::Floor($t / 60), ($t % 60), $days.Count, $days[0], $days[-1]
} 2>&1 | Tee-Object "$HOME\paste-out\aw-vn-total.txt"
```

What can make the number wrong:
- **Same exe name:** programs are told apart by exe name, not by folder. Today's VNs all have different names, but two VNs on the same engine with the same exe name (`game.exe`) would add up together. Separate them by window title.
- **Launchers and config tools** (`leylinelauncher.exe`, `CONFIG.exe`) are counted apart from their VN.
- **One laptop only:** this block and the one above query the local ActivityWatch, so they see only the laptop they run on. For a VN played on both, use [`playtime`](#playtime-the-games-and-their-time-both-laptops) or the read block over both laptops' totals files.
- **Auto-advance:** a stretch of 10 minutes or more without input counts nothing (3 minutes before 2026-12-14).

## Incidents

- [2026-12-15: the play-time totals task's second run failed, and the task said it succeeded](../incidents/2026-12-15-play-totals-task-failed-silently.md) (resolved)

The blocks print plain text on purpose. In PowerShell 5.1, a `Select-Object` result that follows a table with different columns prints as blank lines.
