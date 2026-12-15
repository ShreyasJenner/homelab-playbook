# Research: Recording and backing up VN play time

```
Question:   How should VN play time be recorded and backed up on both laptops, so a VN's total can
            be read for a VNDB vote years later, without backing up every window title? And how
            do VN readers normally count reading time?
Researched: 2026-12-02, from ActivityWatch source code (the commits pinned by the v0.14.3 tag),
            its docs and release pages, VNDB's source code and docs, Microsoft's Win32 docs, the
            repos and docs of other trackers, and community forums (labelled). No host access.
Fits:       ActivityWatch on the Surface and the Omen (Windows, as alice, local only; backed up through Syncthing to homelab and restic)
```

[ActivityWatch](../services/activitywatch.md) v0.14.3 runs on the Surface's Windows side as alice since 2026-11-30, installed per-user by winget. aw-server (Python) listens on 127.0.0.1:5600 only. It has two buckets, `aw-watcher-window_laptop-3` and `aw-watcher-afk_laptop-3`, and starts from `ActivityWatch.lnk` in alice's Startup folder. On 2026-12-02 the full export was 36,907 characters after 3 days (229 window events, 27 AFK events). The aw-server data folder was 0.1 MB. Both watcher configs held only the commented defaults: AFK `timeout = 180`, `poll_time = 5`; window `exclude_title = false`, `exclude_titles = []`, `poll_time = 1.0`. Totals are read with a query that keeps window time only while not AFK and merges it by `app`, the exe name (`SR_En.exe` for Symphonic Rain). Tsukihime runs as tsukiweb in Firefox, so it shows up only as `firefox.exe` plus a window title. Nothing backs any of it up yet, and ActivityWatch isn't on the Omen. Saves already travel through the `ludusavi` folder in [Syncthing](../services/syncthing.md), and homelab keeps versions that restic backs up nightly.

All version numbers and dates below are from 2026-12-02 unless marked otherwise.

## Summary

1. **Recommended: keep ActivityWatch, stop titles reaching it at all, and back up per-day totals as CSV.** Install ActivityWatch on the Omen the same way as on the Surface. On both laptops:
   - Add two `privacy_filter` rules to `aw-watcher-window.toml`. They replace every window title with `excluded` before it is sent to aw-server, except Tsukihime's title, which becomes the label `Tsukihime` ([Tsukihime](#tsukihime-without-keeping-titles)). This option is new: it was added on 2026-10-14 ([aw-watcher-window#135](https://github.com/ActivityWatch/aw-watcher-window/pull/135)) and is in the commit that v0.14.3 ships ([privacy_filter.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/privacy_filter.py)).
   - A daily scheduled task, run as alice without elevation, asks aw-server for **active minutes per day per exe**. It names each exe's `C:\Games\<Title>` folder and rewrites that laptop's `totals-<host>.csv`. Each run recomputes the days from three days before the newest row up to today. That makes it idempotent and lets it catch up after missed runs.
   - The CSVs go into a **new Syncthing folder, `playtime`**, shared by both laptops and homelab. homelab keeps versions and restic backs it up. Keep every row forever: the file grows by a few hundred KB a year (estimate).
2. **Auto-advance:** ActivityWatch's AFK timeout is a single setting for all programs. When it fires, the AFK period is dated back to the last input ([afk.py](https://github.com/ActivityWatch/aw-watcher-afk/blob/fe882b63aa9a99ebe371c0b04165b794a6c22d15/aw_watcher_afk/afk.py)). So today, any auto-advance stretch longer than 3 minutes counts **zero**, not 3 minutes. If auto mode is used, raise `timeout` to about 600 s on both laptops. Only VN totals are ever read, so the over-count on other programs doesn't matter.
3. **Full exports are optional and not needed for VNDB.** Once titles are filtered, a monthly `/api/0/export` holds only exe names and times. If one is wanted, each laptop overwrites one file in its own folder, shared with homelab only. Server versioning and restic keep the history.
4. **Runner-up: a small watcher of our own** (PowerShell 5.1 with `GetForegroundWindow`, the process path and `GetLastInputInfo`). It is the only candidate that records the full exe path and can give VN exes a longer idle timeout. But it is new, untested code to keep running on two laptops, and it would replace a tool that already works. Revisit it only if exe names collide or auto-mode accuracy turns out to matter more.
5. **Not suitable:** the current draft of a weekly full export alone (titles in every copy, and reading a total back needs a working ActivityWatch), Playnite, Shiori RPC, LunaTranslator, exSTATic, Tockler, and ActivityWatch's own `aw-sync`. ManicTime's free edition is workable but brings no gain ([Other trackers](#other-trackers-checked)). See [Comparison](#comparison).
6. **The 3 days already recorded are carried over by the first run of the task**, which back-fills from 2026-11-30. Their titles stay in the Surface's local database and never reach the backup. Removing them is optional ([Migrating](#migrating-the-existing-history)).
7. **VNDB asks for one number per playthrough:** hours and minutes, plus the release, language, vote type and a reading speed. It wants "exact measurements" but accepts estimates, and counts a time only if all normal/true endings were finished ([VNLengthVote.js](https://code.blicky.net/yorhel/vndb/src/branch/master/js/user/VNLengthVote.js)). It gives no rule on idle time, menus or auto mode that could be found (Unverified, see [VNDB](#what-vndb-asks-for)). Per-day rows let a single run be added up on its own.

## Comparison

Weights are the brief's, in order: accuracy, robustness, privacy, effort. "Omen" means it runs there as alice, without elevation, under PowerShell 5.1.

| Candidate | Accuracy | Robustness | Privacy | Effort | Omen | Verdict |
|---|---|---|---|---|---|---|
| **1. ActivityWatch + weekly full export** (current draft) | Idle removed (180 s, global). Sunshine counted. Exe name only, no folder | Export is cumulative, so one good file is enough. Reading it back needs ActivityWatch, and `/api/0/import` refuses a bucket that already exists | Every title, in every copy | Low | Yes | Weaker than 2 |
| **2. ActivityWatch + per-day CSV** (recommended) | As 1. The folder comes from looking the exe up in `C:\Games` | Each run rewrites recent days. Catches up after missed runs. Atomic replace. Old rows survive a wiped database | Exe names and minutes only. With the filter, titles never stored | Low to medium: one script, one task, one config edit | Yes | **Recommended** |
| **3. `exclude_title` / `exclude_titles`** | Same as 1. `exclude_title` would also hide Tsukihime | n/a: changes what's stored, not the backup | Titles replaced with `excluded` before sending | Config only | Yes | Use `privacy_filter` with 2 instead (more control). `exclude_titles` works as a fallback |
| **4. Own watcher** (PowerShell or AutoHotkey) | Best: full exe path, a timeout per VN, Sunshine via `GetLastInputInfo` | Depends on our code: resume after sleep, crashes, flush interval. Untested | Only what it writes | Medium to high: write, test, keep running on both laptops | Yes (AutoHotkey needs installing) | Runner-up |
| **5a. Playnite** 10.66 (2026-11-29) | Counts only launches through Playnite. No idle exclusion found | Own database, per-PC | Library only | Shortcuts and Sunshine apps would have to be repointed | Yes | Ruled out (again) |
| **5b. ManicTime** v2026.3.1 (free edition) | Away after a global timeout (default 10 min). Exe path not documented | SQLite, CSV/Excel export and a CLI; schema may change between releases | Titles can be switched off, but then Tsukihime can't be told apart (no allowlist) | A second app on both laptops. Closed source | Probably (portable zip; per-user install not documented) | Workable, no gain over 2 |
| **5c. Tockler** | Idle detection, apps and titles | Own database | Records titles | A heavy app | Unverified | Overkill |
| **6a. Shiori RPC** v3.1.0 (2026-12-02) | Time per VN and per day, found by window title. **No input-idle detection** | One YAML file per VN in `%APPDATA%`. Import replaces data, no merging | Optional cloud and Discord | Low, but it's a Discord-presence app | Yes | No: counts idle |
| **6b. LunaTranslator** | Foreground time of a registered game exe, every 10 s. No input idle | SQLite, per-PC | Local | Heavy (a translator) | Yes | No |
| **6c. exSTATic** | Time between hooked text lines, up to "Max AFK Time". Needs Textractor | Browser extension storage, CSV export | Local | Medium: Textractor + extension, per VN | Yes | No: for learners using a texthooker |
| **aw-sync** (bundled) | Same data as 1 | Copies every device's full data to every device | Titles to the other laptop unless filtered | Best with aw-server-rust, per its docs | Yes | No |

## ActivityWatch internals that decide this

Read from the submodule commits that the `v0.14.3` tag pins (released [2026-11-15](https://github.com/ActivityWatch/activitywatch/releases/tag/v0.14.3); the repo had about 19,900 stars). aw-watcher-window `76b3f6f`, aw-watcher-afk `fe882b6`, aw-server `277609e`, aw-core `14dd37c`, aw-qt `c31456c`.

**What the window watcher records on Windows.** Each poll (every `poll_time`, 1 s) takes the foreground window. It stores `{"app": <exe file name>, "title": <window title>}`, and nothing else ([lib.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/lib.py)). `get_app_path()` finds the full path, but `get_app_name()` keeps only `os.path.basename(path)` ([windows.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/windows.py)). **So ActivityWatch can't record the exe path or the `C:\Games` folder.** For elevated processes it falls back to WMI, which also gives only the name. When there is no foreground window (lock screen, UAC), nothing is sent.

**Title options, in the order they run** ([main.py `transform_window`](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/main.py)). All of them run inside the watcher, **before** the heartbeat is sent, so a removed title is never stored:
1. `privacy_filter` (array of tables): each rule has a Python regex `pattern` (case-sensitive unless it has `(?i)`), a `field` (`title` by default, or `app`), and an `action`. `redact` replaces the value (default `excluded`), and `drop` discards the event. Rules run in order, and a `redact` doesn't stop later rules ([privacy_filter.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/privacy_filter.py), [README](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/README.md#privacy-filter)).
2. `exclude_apps`: case-insensitive regexes on the exe name. A match isn't logged at all, and the next event isn't merged across the gap.
3. `exclude_titles`: case-insensitive regexes (`re.search`). A matching title becomes `excluded`. The time is still counted, under the same app.
4. `exclude_title = true`: every title becomes `excluded`. That would also hide Tsukihime, so it's not used here.

These keys sit in the `[aw-watcher-window]` table of the config ([config.py](https://github.com/ActivityWatch/aw-watcher-window/blob/76b3f6f5804095847470720cbcf96760887d7ac4/aw_watcher_window/config.py)). The upstream docs list only `exclude_title` and `poll_time` ([configuration](https://docs.activitywatch.net/en/latest/configuration.html)). Their "Filtering data" page still calls filtering "a planned feature" ([filtering-data](https://docs.activitywatch.net/en/latest/features/filtering-data.html)), so the source is the reference here. The watcher logs each window at DEBUG level only (`logger.debug(current_window)`), so the default log keeps no titles.

**The AFK watcher.** On Windows it reads `GetLastInputInfo` every `poll_time` (5 s) ([windows.py](https://github.com/ActivityWatch/aw-watcher-afk/blob/fe882b63aa9a99ebe371c0b04165b794a6c22d15/aw_watcher_afk/windows.py)). Once input has been idle for `timeout` seconds or more (180 by default), the AFK event **starts at the last input**, not when the timeout ran out ([afk.py](https://github.com/ActivityWatch/aw-watcher-afk/blob/fe882b63aa9a99ebe371c0b04165b794a6c22d15/aw_watcher_afk/afk.py)). So a gap shorter than the timeout counts in full, and a longer one counts zero. There is one timeout for everything, set in `aw-watcher-afk.toml` or with `--timeout` ([config.py](https://github.com/ActivityWatch/aw-watcher-afk/blob/fe882b63aa9a99ebe371c0b04165b794a6c22d15/aw_watcher_afk/config.py), [docs](https://docs.activitywatch.net/en/latest/configuration.html)). **Nothing sets a timeout per app.** `is_screen_locked()` always returns `False` on Windows, so a locked screen counts as AFK only after the timeout.

**Only alice's time.** `GetLastInputInfo` "provides session-specific user input information for only the session that invoked the function" ([Microsoft](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getlastinputinfo)). ActivityWatch starts only from alice's Startup folder. So time in the second account isn't recorded, and if alice stays signed in in the background, its session sees no input and goes AFK. What `GetForegroundWindow` returns in a background session is Unverified, but the AFK filter removes that time anyway.

**Sunshine.** The same page notes that input from `SendInput` updates the last-input time. Current Sunshine also injects input through virtual HID devices (`libvirtualhid`, [input.cpp](https://github.com/LizardByte/Sunshine/blob/master/src/platform/windows/input.cpp)). The real test is the Surface's, on 2026-11-30: a streamed session counted in full, with taps from the phone as input. Run the same test on the Omen once Sunshine is set up there. Its Sunshine version and input path may differ (Unverified).

**Queries and per-day totals.** `/api/0/query/` takes a list of `timeperiods` and runs the query once per period, returning one result per period ([rest.py](https://github.com/ActivityWatch/aw-server/blob/277609e35de861399b0e831a4c1b494dbbde38a5/aw_server/rest.py), [api.py `query2`](https://github.com/ActivityWatch/aw-server/blob/277609e35de861399b0e831a4c1b494dbbde38a5/aw_server/api.py)). `query_bucket` **clips events to the period** ([peewee.py `get_events`](https://github.com/ActivityWatch/aw-core/blob/14dd37ccbfc026836fca592b96b82b85fbda7322/aw_datastore/storages/peewee.py)), so a session over midnight splits correctly between two days. One request with one period per local day therefore gives exact per-day totals. Results for finished periods are cached in memory, which is harmless here. `find_bucket("aw-watcher-afk_")` returns the **first** bucket whose name contains the string ([functions.py](https://github.com/ActivityWatch/aw-core/blob/14dd37ccbfc026836fca592b96b82b85fbda7322/aw_query/functions.py)). Name buckets exactly in the script, in case imported or synced buckets appear later.

**Export and import.** `GET /api/0/export` returns every bucket with every event, with IDs removed, as `{"buckets": {...}}` ([rest.py](https://github.com/ActivityWatch/aw-server/blob/277609e35de861399b0e831a4c1b494dbbde38a5/aw_server/rest.py), [docs](https://docs.activitywatch.net/en/latest/features/exporting-data.html)). There's also `/api/0/buckets/<id>/export` and a CSV export per bucket. `POST /api/0/import` **refuses any bucket that already exists** ("Delete it first or rename the bucket before importing"). It checks first, so a refused import writes nothing, and a failed one is rolled back ([api.py `import_all`](https://github.com/ActivityWatch/aw-server/blob/277609e35de861399b0e831a4c1b494dbbde38a5/aw_server/api.py)). The watchers create their buckets as soon as they start. So a restore means either renaming the bucket IDs in the file, or importing into an empty database before the watchers run (untested).

**Upgrades and reinstalls.** Data lives under `%LOCALAPPDATA%\activitywatch\activitywatch\aw-server`, apart from the program. An installer upgrade keeps it, but quit ActivityWatch from the tray first ([updating](https://docs.activitywatch.net/en/latest/updating.html), [directories](https://docs.activitywatch.net/en/latest/directories.html)). The database file is `peewee-sqlite.v2.db`, and the schema is migrated in place on start ([peewee.py](https://github.com/ActivityWatch/aw-core/blob/14dd37ccbfc026836fca592b96b82b85fbda7322/aw_datastore/storages/peewee.py)). v0.14.3 still starts the Python `aw-server` by default ([aw-qt config.py](https://github.com/ActivityWatch/aw-qt/blob/c31456c1d64a5edc12b1d059e11868a371e51db3/aw_qt/config.py)). The docs say a later version will switch to aw-server-rust, which imports the Python database once on its first start ([migrating](https://docs.activitywatch.net/en/latest/migrating.html)). After such an upgrade, check old totals with the lifetime block on the service page. The CSVs don't depend on any of this: they're plain files outside ActivityWatch.

**aw-sync** (bundled since v0.13) writes each device's full data into a synced folder, and every device imports every other device's data. It works best with aw-server-rust ([syncing](https://docs.activitywatch.net/en/latest/syncing.html)). That puts one laptop's full history, titles included, on the other laptop. It's the wrong shape for this brief.

## The recommended method

### 1. Filter titles at the watcher (both laptops)

Append to `%LOCALAPPDATA%\activitywatch\activitywatch\aw-watcher-window\aw-watcher-window.toml`, below the commented defaults, then quit and restart ActivityWatch. Untested sketch:

```toml
# Tsukihime (tsukiweb in Firefox) keeps a label; check its real title on the host first.
[[aw-watcher-window.privacy_filter]]
pattern     = "^Tsukihime( . Mozilla Firefox)?$"
action      = "redact"
replacement = "Tsukihime"

# Every other title becomes "excluded" before it is stored.
[[aw-watcher-window.privacy_filter]]
pattern     = "^(?!Tsukihime$)"
action      = "redact"
replacement = "excluded"
```

The second rule's `^(?!Tsukihime$)` matches every title except the exact label the first rule wrote. Python's `re.search` only tries `^` at the start without the MULTILINE flag. The `.` stands for Firefox's separator character, so the file needs no special characters. After the change, the window bucket holds `app` plus `excluded` or `Tsukihime`. Consecutive events with the same data merge, so the bucket should also grow more slowly (Unverified). Without `privacy_filter`, `exclude_titles = ["^(?!Tsukihime( . Mozilla Firefox)?$)"]` gets close: it turns every other title into `excluded` and keeps Tsukihime's full window title, with no label. Check it: after a restart, the existing totals block on the [service page](../services/activitywatch.md) should list only `excluded` and `Tsukihime` titles for new time.

### 2. The totals file

One file per laptop, `totals-<host>.csv`, named after the bucket's host suffix: `laptop-3` on the Surface. The Omen's suffix is probably its hostname, `desktop-pc` (Unverified), or the script can take a fixed name. Columns:

```
date,host,exe,vn,minutes
2026-11-30,laptop-3,SR_En.exe,Symphonic Rain,6.2
```

- `date`: the local calendar day. Periods run from local midnight to local midnight, with that day's offset, so daylight saving changes are handled.
- `exe`: ActivityWatch's `app`.
- `vn`: the `C:\Games\<Title>` folder that holds a file with that exe name, when exactly one does. `Tsukihime` when the title label says so. Empty otherwise: launchers, other programs, or two VNs sharing `game.exe`. Once set, a label is kept even after `removegame` deletes the folder.
- `minutes`: active (not-AFK) minutes, to one decimal.

Every program's exe name is kept, not just VNs. Exe names say much less than titles, and a VN whose exe sits outside `C:\Games` isn't lost. If that's still too much, keep only rows with a `vn`.

**Idempotent by design.** Each run reads the existing CSV and keeps every row older than its start day. It recomputes from (newest date − 3 days) to today and replaces those days. Re-running a day gives the same rows. After a missed week, or a laptop off for a month, the next run covers the whole gap, because ActivityWatch keeps all events. Today's partial row is rewritten the next day. If a recomputed day comes back empty while the old file had rows for it (a wiped or reinstalled database), the old rows are kept. **Crash safety:** the new file is written to `%TEMP%` (same drive) and swapped in with `[IO.File]::Replace`. A crash leaves either the old file or the new one, never half of each.

**Scheduling.** One task per laptop, created as alice without elevation: run only when alice is logged on, at logon (delayed 10 minutes, so aw-server is up) and daily at noon, with "run as soon as possible after a missed start". Whether `Register-ScheduledTask` for one's own account works without elevation on these laptops is Unverified. Start it with `powershell.exe -NoProfile -WindowStyle Hidden -File …`. A console may flash briefly.

### 3. Script sketch (untested)

```powershell
# Write-PlayTotals.ps1  - UNTESTED SKETCH. As alice, no elevation, Windows PowerShell 5.1.
param([string]$Dir = "$env:USERPROFILE\playtime", [int]$Overlap = 3, [string]$Since = '2026-11-30')
$ErrorActionPreference = 'Stop'
$aw   = 'http://127.0.0.1:5600/api/0'
$ids  = (Invoke-RestMethod "$aw/buckets/").PSObject.Properties.Name
$win  = @($ids | Where-Object { $_ -like 'aw-watcher-window_*' -and $_ -notlike '*synced-from*' })[0]
$afk  = @($ids | Where-Object { $_ -like 'aw-watcher-afk_*'    -and $_ -notlike '*synced-from*' })[0]
$hostTag = $win.Substring('aw-watcher-window_'.Length)
$csv  = Join-Path $Dir "totals-$hostTag.csv"
$old  = @(); if (Test-Path $csv) { $old = @(Import-Csv $csv) }

# Days to recompute: from (newest row - Overlap) or $Since, to today. Local midnights.
$newest = if ($old.Count) { ($old.date | Sort-Object)[-1] } else { $null }
$start = if ($newest) { (Get-Date $newest).AddDays(-$Overlap) } else { Get-Date $Since }
$days = @(); for ($d = $start.Date; $d -le (Get-Date).Date; $d = $d.AddDays(1)) { $days += $d }
$periods = $days | ForEach-Object { '{0}/{1}' -f ([DateTimeOffset]$_).ToString('o'), ([DateTimeOffset]$_.AddDays(1)).ToString('o') }

$q = @(
  "afk = flood(query_bucket(`"$afk`"));",
  "win = flood(query_bucket(`"$win`"));",
  'win = filter_period_intersect(win, filter_keyvals(afk, "status", ["not-afk"]));',
  'RETURN = merge_events_by_keys(win, ["app", "title"]);'
)
$body = @{ timeperiods = @($periods); query = $q } | ConvertTo-Json -Depth 4
$res  = Invoke-RestMethod -Method Post "$aw/query/" -ContentType 'application/json' -Body $body

# exe name -> the one C:\Games\<Title> folder that holds it; old labels win when the folder is gone.
$folders = @{}
Get-ChildItem 'C:\Games' -Directory | ForEach-Object {
  $t = $_.Name; Get-ChildItem $_.FullName -Recurse -File -Filter *.exe -ErrorAction SilentlyContinue |
    ForEach-Object { $folders[$_.Name] = @($folders[$_.Name]) + $t | Where-Object { $_ } | Sort-Object -Unique } }
$known = @{}; $old | Where-Object { $_.vn } | ForEach-Object { $known[$_.exe] = $_.vn }

$new = for ($i = 0; $i -lt $days.Count; $i++) {
  $date = $days[$i].ToString('yyyy-MM-dd')
  @($res[$i]) | Where-Object { $_.duration -gt 0 } | ForEach-Object {
    $vn = if ($_.data.title -eq 'Tsukihime') { 'Tsukihime' }
          elseif (@($folders[$_.data.app]).Count -eq 1) { @($folders[$_.data.app])[0] }
          else { $known[$_.data.app] }
    [pscustomobject]@{ exe = $_.data.app; vn = $vn; s = $_.duration }
  } | Group-Object exe, vn | ForEach-Object {
    [pscustomobject]@{ date = $date; host = $hostTag; exe = $_.Group[0].exe; vn = $_.Group[0].vn
                       minutes = [math]::Round(($_.Group | Measure-Object s -Sum).Sum / 60, 1) } }
}
# Keep old rows before $start, and old rows for any recomputed day that came back empty.
$newDates = @($new | ForEach-Object date | Sort-Object -Unique)
$keep = $old | Where-Object { [datetime]$_.date -lt $start -or $newDates -notcontains $_.date }
$all  = @($keep) + @($new) | Sort-Object date, exe

$tmp = Join-Path $env:TEMP "totals-$hostTag.csv.tmp"
$all | Export-Csv $tmp -NoTypeInformation -Encoding UTF8
if (Test-Path $csv) { [IO.File]::Replace($tmp, $csv, $null) } else { Move-Item $tmp $csv }
```

Known gaps in the sketch: PowerShell 5.1 may unwrap a one-element result, so check `$res[$i]` on a day with a single event. `Get-ChildItem -Recurse` over `C:\Games` takes a few seconds. A `vn` from the folder scan is a guess when a VN ships two exes, for example a launcher. The first real run should be compared against the service page's totals block for the same days.

**Reading the totals** for a VNDB vote: add up both laptops' files. Untested sketch:

```powershell
& {
  $vn = 'Symphonic Rain'; $from = '2026-11-01'; $to = '2099-12-31'
  $rows = Get-ChildItem "$HOME\playtime\totals-*.csv" | ForEach-Object { Import-Csv $_.FullName } |
          Where-Object { $_.vn -eq $vn -and $_.date -ge $from -and $_.date -le $to }
  $t = [int][math]::Round(($rows | ForEach-Object { [double]$_.minutes } | Measure-Object -Sum).Sum)
  $d = @($rows.date | Sort-Object -Unique)
  '{0}: {1}h {2:00}m on {3} days, {4} to {5}, from {6}' -f $vn, [math]::Floor($t/60), ($t % 60), $d.Count, $d[0], $d[-1], (($rows.host | Sort-Object -Unique) -join ' + ')
} 2>&1 | Tee-Object "$HOME\playtime-total.txt"
```

## Tsukihime without keeping titles

tsukiweb's `index.html` sets `<title>Tsukihime</title>` ([tsukiweb-public](https://github.com/requinDr/tsukiweb-public/blob/main/index.html)). No `document.title` change turned up in its `src/` files on 2026-12-02, so the Firefox window should read `Tsukihime — Mozilla Firefox`. Unverified on the host: the locally served copy may be another version, and Firefox's separator should be read off the window. The two `privacy_filter` rules above turn that title into the label `Tsukihime` and drop all others. That's the allowlist the brief asked for, and it works without the Firefox web watcher. Limits:
- A rule matches one field, so it can't also check that the app is `firefox.exe`. Any window titled exactly `Tsukihime…Mozilla Firefox` counts. An exact anchored pattern keeps that narrow: a wiki page titled "Tsukihime - Wikipedia" wouldn't match.
- If the tab isn't the active one, the title is that of the other tab, and the time isn't counted as Tsukihime. That's correct.
- Before adding the rules, read the real title with the existing totals block on the [service page](../services/activitywatch.md), which shows Firefox titles matching `tsuki|localhost`.
- To add more browser-based VNs later, add one rule per title and widen the second rule's lookahead (`^(?!(Tsukihime|Other)$)`).

## Auto-advance and the idle timeout

- **What happens now:** with `timeout = 180`, a stretch of auto mode with no input for 3 minutes or more counts **nothing**, from the last click or tap on ([afk.py](https://github.com/ActivityWatch/aw-watcher-afk/blob/fe882b63aa9a99ebe371c0b04165b794a6c22d15/aw_watcher_afk/afk.py)). The service page's line "auto-advance stops counting after 3 minutes" undersells it: the first 3 minutes are dropped too.
- **ActivityWatch can't set a timeout per exe.** The AFK watcher knows nothing about windows, and the AFK bucket keeps only afk/not-afk periods, not raw input times. So the query can't recompute idle with another threshold afterwards.
- **Options, simplest first:**
  1. Raise `timeout` on both laptops, for example to 600 (10 minutes), in `aw-watcher-afk\aw-watcher-afk.toml` (uncomment it, then restart ActivityWatch; [docs](https://docs.activitywatch.net/en/latest/configuration.html)). Auto-mode stretches up to 10 minutes count in full. A walk-away with a VN in front counts in full if you're back within 10 minutes, and as zero if longer. Other programs get over-counted too, but their totals aren't used. **This is the suggestion if auto mode is used.** Use the same value on both laptops so their totals stay comparable, and write it in the VNDB vote's notes.
  2. Keep 180 and tap now and then during auto mode. Note that on a VNDB vote.
  3. Post-process in the totals script: count an AFK period as active when the same VN was in front before and after it and it was shorter than N minutes. That's possible with the query API, but it's more code (Unverified).
  4. An own watcher could use a longer timeout only while a `C:\Games` exe is in front.
- tsukiweb also has an auto-play mode (it holds a wake lock, [`useAutoPlayWakeLock.ts`](https://github.com/requinDr/tsukiweb-public/blob/main/src/features/game/hooks/useAutoPlayWakeLock.ts)), so the same applies there.

## Own watcher (runner-up), in outline

PowerShell 5.1 with `Add-Type` for `GetForegroundWindow`, `GetWindowThreadProcessId` and `GetLastInputInfo`. `(Get-Process -Id $pid).Path` gives the full exe path, so the `C:\Games\<Title>` folder comes straight from the path. Poll every 5 s. Add the elapsed time, capped at twice the poll interval so sleep and resume don't count, to a per-(day, folder) table in memory. Flush it every minute by temp file and replace. Use a longer timeout (say 10 minutes) when the foreground exe is under `C:\Games`, and 3 minutes otherwise. Start it at alice's logon from a scheduled task. AutoHotkey v2 could do the same, but it's one more program to install on two laptops.

Costs and unknowns: a long-running `powershell.exe` per laptop. A crash loses up to a minute. `Get-Process .Path` returns nothing for a VN running elevated, and whether the WMI fallback works without elevation is Unverified. And there's code to write, test and maintain. It would also replace ActivityWatch's dashboard. Its accuracy gains (folder identity, timeout per VN) are real but small for today's VNs: their exe names are distinct, and option 1 above covers most of the auto-mode problem.

## Other trackers checked

- **Playnite** 10.66 (released [2026-11-29](https://github.com/JosefNemec/Playnite/releases/tag/10.66)): "games need to be started via Playnite for Playnite to track them properly" ([FAQ](https://api.playnite.link/docs/manual/library/games/faq.html)). It can track by folder. No setting to exclude idle time is documented, and a request to pause tracking is still open ([#3716](https://github.com/JosefNemec/Playnite/issues/3716), opened 2024-03-25). Whether it counts idle time was not read in its source, so the 2026-11-30 finding stands as "Source: earlier session, Unverified". It's still ruled out for needing launches through Playnite.
- **Shiori RPC** v3.1.0 ([released 2026-12-02](https://github.com/lennmoe/shiori/releases/tag/v3.1.0), repo created 2026-09-25, 145 stars): a Windows app that installs without admin rights. It finds the VN by its window title, keeps "time per VN and per day", and syncs with VNDB lists ([README](https://github.com/lennmoe/shiori#readme)). Data is one YAML file per VN in `%APPDATA%\moe.lenn.shiori\games\` ([docs](https://shioridocs.vercel.app/data/)). Its only idle option is "Go idle when the VN isn't the active window", off by default, after 60 s ([settings](https://shioridocs.vercel.app/settings/), [config.rs](https://github.com/lennmoe/shiori/blob/main/src-tauri/src/config.rs)). Its Rust sources have no input-idle check (searched for `GetLastInputInfo`, `idle` and `afk`). Import replaces data rather than merging, so two laptops can't be combined. Ruled out on accuracy.
- **LunaTranslator** ([repo](https://github.com/HIllya51/LunaTranslator), about 14,400 stars): every 10 s it records whether the foreground process's exe path belongs to a game registered in it, into a `trace_strict` SQLite table ([somedatabase.py](https://github.com/HIllya51/LunaTranslator/blob/HEAD/src/LunaTranslator/myutils/somedatabase.py)). It has no input-idle check, so idle time with the VN in front counts.
- **exSTATic** ([repo](https://github.com/KamWithK/exSTATic), last push 2025-09-28): a browser extension fed by Textractor. It counts time while new text lines keep arriving, until the gap passes "Max AFK Time", and keeps daily stats per title with a CSV import/export ([media_storage.ts](https://github.com/KamWithK/exSTATic/blob/HEAD/src/storage/media_storage.ts), [README](https://github.com/KamWithK/exSTATic#readme)). Its idea of activity (new text) handles auto mode well, but it needs a texthooker for every VN.
- **ManicTime** for Windows, v2026.3.1 (released 2026-11-25, [download](https://www.manictime.com/download/windows)), closed source. Looked at again on 2026-12-02 at the user's request:
  - **Free edition:** "You can use free version of ManicTime for Windows in any setting", with no time limit stated ([licence types](https://docs.manictime.com/win-client/faq/license-types)). The 30-day trial is for the paid versions. The paid-only features are tagging, timesheets, alerts, scheduled backup, password protection and connecting to a ManicTime Server, among others ([licence-only features](https://docs.manictime.com/win-client/faq/license-only-features)). Tracking, privacy and export aren't on that list, so they're probably free (inferred). "Licenses purchased before 1 October 2025 won't work with this version" ([download](https://www.manictime.com/download/windows)).
  - **Idle:** it "marks time as Away after the configured period without keyboard or mouse activity". The default is 10 minutes, set once for everything; no page mentions a timeout per app. "Don't go away if any application is preventing sleep" is a setting ([tracking settings](https://docs.manictime.com/win-client/settings/tracking)). tsukiweb holds a wake lock in auto-play, so that setting might cover Tsukihime's auto mode (inferred, untested).
  - **Titles:** "Track window titles and documents", when unchecked, "still tracks applications but does not record their window titles". It can also skip given apps or stop tracking when a word is in a title ([tracking settings](https://docs.manictime.com/win-client/settings/tracking)). There's no allowlist that keeps one title as a label, so with titles off Tsukihime is just Firefox.
  - **Exe path:** not documented.
  - **Data:** `ManicTimeCore.db` and `ManicTimeReports.db` (SQLite) in `%LOCALAPPDATA%\Finkit\ManicTime\` ([database location](https://docs.manictime.com/win-client/faq/database-location)). Export to Excel or CSV, and a command-line interface; the docs warn that "the internal database schema can change between releases" ([export](https://docs.manictime.com/win-client/faq/export)).
  - **Two PCs:** combining them needs ManicTime Server (paid licence) or the cloud plan (from $9 a month, [pricing](https://www.manictime.com/pricing)). A totals file per laptop would work around that, as in the recommended method.
  - **Install:** per-user without admin isn't documented. A portable zip keeps program and data in one folder ([portable](https://docs.manictime.com/win-client/faq/portable-version)).
  - **Verdict:** workable, but no gain over the recommended method: a second app on both laptops, no Tsukihime label, a less documented scripted export, and closed source. Its 10-minute default timeout is matched by ActivityWatch's `timeout = 600`.
- **Tockler** (v4.0.21, 2025-04-10, about 1,080 stars, [README](https://github.com/MayGo/tockler)) records apps, window titles and idle. It's a general time tracker with more data than needed, and no gain over ActivityWatch here.
- **VNTimeTracker** (Python, with an "AFK Threshold") showed up only as a search snippet of a vnclub.org guide that now returns HTTP 410. No repo was found. Unverified.

## What VNDB asks for

From VNDB's source (its form script [VNLengthVote.js](https://code.blicky.net/yorhel/vndb/src/branch/master/js/user/VNLengthVote.js), last changed 2025-06-12, and [VN/Length.pm](https://code.blicky.net/yorhel/vndb/src/branch/master/lib/VNWeb/VN/Length.pm)):
- **Up to 5 playthroughs per user per VN**, since 2025-06-12. Each one has:
  - **Release(s)** and **language(s)**.
  - **Play time:** "How long did you take to finish this VN? Exact measurements are preferred, but a rough estimate will do as well." Hours and minutes, from 1 minute up to 435 h 59 m.
  - **Vote type:**
    - **Counted:** counts towards the public average. "Only vote if you have completed all normal/true endings!" If not finished, "select the 'Uncounted' option instead."
    - **Uncounted:** listed, but not averaged.
    - **Private:** neither counted nor shown.
    - A VN still in development can't take counted votes.
  - **Reading speed** (counted votes only):
    - **Slow:** "e.g. low language proficiency or extra time spent on gameplay".
    - **Normal:** "no content skipped, all voices listened to end".
    - **Fast:** "fast reader or skipping through voices and gameplay".
  - **Notes:** "Did you complete all the bad endings, did you use a walkthrough, how did you measure? etc."
- The VN page shows the median and average per speed, and overall, from counted, non-private votes ([Length.pm](https://code.blicky.net/yorhel/vndb/src/branch/master/lib/VNWeb/VN/Length.pm)).
- The VN entry's own **Length** field is a "very rough estimate of the time required to finish all endings" ([VNDB d2](https://vndb.org/d2)).
- **No rule on menus, auto mode, idle time or rereads was found.** VNDB's forum couldn't be read: it returned a bot check, and HTTP 503 to the fetcher. So any guidance posted by staff there is Unverified. What the form implies: count the time it took you to finish, one run per playthrough. Listening to voices to the end is "Normal", so auto-advance time is reading time. Say in the notes how it was measured.

What this means for the totals:
- Narrow the dates to one run, so a reread is its own playthrough.
- Partial runs and unfinished routes are Uncounted.
- Launcher or config exes (`leylinelauncher.exe`, `CONFIG.exe`) are menus, not reading. Leave them out, or add them in and say so in the notes.
- Write the AFK timeout in the notes, e.g. "ActivityWatch active time, idle over 10 min excluded".

## How VN readers count reading time

Community sources, labelled as such. Nothing here is a standard.
- **The tool decides what gets counted.** In the tools above:
  - Launchers count from launch to exit (Playnite).
  - Window trackers count foreground or open time, idle included (Shiori, LunaTranslator).
  - Learner tools count while text keeps arriving (exSTATic).
  - ActivityWatch counts foreground time minus input idle.
- **Japanese learners** often log time per VN or per chapter with a texthooker and stats tools. Some convert VNDB lengths to characters per hour (community: [Natively forum](https://forums.learnnatively.com/t/experience-data-from-reading-first-visual-novel-chaos-head-noah/7081), 2024-02-16, a reader who tracked "reading length per chapter" and finished in "~91 hours"). How they treat auto mode or idle time wasn't stated in what was found.
- No common convention on menus, auto mode or idle turned up. VNDB's notes field, which asks "how did you measure?", suggests readers measure differently and are expected to say how.

## Retention and destination

**Sizes.**
- **Raw export:** 36,907 characters for 3 days with titles, about 12 KB a day. A full export repeats the whole history every time, so weekly full exports kept forever would grow with the square of time: roughly 100 MB after a year at that rate (estimate). With titles filtered, events merge, and the export should shrink (Unverified).
- **CSV:** a handful of rows a day at about 50 bytes each, so a few hundred KB a year per laptop (estimate).

**What to keep.**
- **Totals:** every row, forever, in one file per laptop. Old days are never rewritten after the 3-day overlap. homelab's staggered versioning (365 days, [Syncthing](../services/syncthing.md)) and nightly restic cover a bad write.
- **Raw export (optional):** don't keep a series. Overwrite one file per laptop (`aw-export-<host>.json`), monthly, and only if it has at least as many events as the file it replaces. homelab's versions and restic snapshots are the series. Save it with `Invoke-WebRequest -OutFile`, without parsing it. Whether PowerShell 5.1's JSON parser copes with exports of several MB is Unverified.

**Destination.** The brief's split decides it:
- **Totals (no titles)** must reach both laptops (the read step adds both files) and homelab. A **new Syncthing folder `playtime`** at `C:\Users\alice\playtime` on both laptops, shared with homelab, does that. homelab already relays between the laptops, since only one is on at a time.
  - Its own folder, rather than a `ludusavi\playtime` subfolder, because `C:\GameSaves\ludusavi` belongs to Ludusavi and gives the second account Modify. And because whether Ludusavi ignores a folder with no `mapping.yaml` in its backup tree is Unverified.
  - On both laptops Syncthing runs as alice (the Surface's boot task uses S4U as alice; the Omen's runs in SyncTrayzor), so a folder in alice's profile is readable. That keeps the second account out (brief item 5).
  - On homelab: one more host folder, for example next to `saves/ludusavi`, with the same staggered versioning, and on restic's list. It's a Syncthing folder, not a new service.
  - The `ludusavi` subfolder stays the fallback: no Syncthing change needed, but check Ludusavi's behaviour first.
- **Titled or raw data, if kept,** must reach homelab only. Syncthing sends a folder to every device it's shared with, and homelab would pass it on to the other laptop. So raw exports need **one folder per laptop** (`aw-export-laptop-3` shared Surface↔homelab only, `aw-export-omen` shared Omen↔homelab only). With the filter in place, only the Surface's first 3 days have titles. **Simplest: keep no raw export**, and let the CSVs be the record.

## Migrating the existing history

- **Carry the 3 days over:** yes, through the CSV. The first run of the script with `-Since 2026-11-30` writes per-day rows for 2026-11-30 to today from the Surface's database. The titled events stay only in the Surface's local database, which is never synced.
- **Remove the titles locally (optional):** ActivityWatch's docs point to aw-client's [`redact_sensitive.py`](https://github.com/ActivityWatch/aw-client/tree/master/examples) example, or to editing the SQLite file ([filtering-data](https://docs.activitywatch.net/en/latest/features/filtering-data.html)). The other route is export, blank the titles, delete the buckets and import, but `/api/0/import` refuses existing buckets and the watchers recreate them on start. Neither is worth it for 3 days of local data unless the titles matter. Untested.
- **Before changing configs:** save one `/api/0/export` to the Surface (not to a synced folder), as the undo for the filter change.
- **Omen:** nothing to carry over, since ActivityWatch isn't installed there. Its file starts on its install day.

## Open points for the install

Answered on the Surface in follow-up 93 (2026-12-14/15) are marked; the [service page](../services/activitywatch.md) has the details.

- Read Tsukihime's exact window title on the Surface before writing the filter. **Answered:** `Tsukihime — Mozilla Firefox` (em dash, U+2014), also in its own Firefox profile.
- Confirm the Omen's bucket suffix, and that winget installs per-user there without elevation.
- Test a streamed session on the Omen once Sunshine is set up.
- Check that a scheduled task for alice registers without elevation, and that `[IO.File]::Replace` works while Syncthing scans the folder. **Answered:** the task registers unelevated. `Replace` works, but not with `$null` as its backup argument, which PowerShell passes as `""`; the sketch in §3 has that bug, use `[NullString]::Value` ([incident](../incidents/2026-12-15-play-totals-task-failed-silently.md)).
- Decide the AFK timeout (180 or 600), the same on both laptops. **Answered:** 600.
- After any ActivityWatch upgrade, check that the `privacy_filter` rules still apply: new titles should read `excluded`.

## Brief

- **Question:** How should VN play time be recorded and backed up on both laptops, so a VN's total can be read for a VNDB vote years later, without backing up every window title? And how do VN readers normally count reading time?
- **Must last:** active minutes per VN per day, with no window titles. Full event history with titles is only a nice-to-have.
- **Both laptops:** the Surface and the Omen, as alice, without elevation, under PowerShell 5.1. A candidate that can't run on the Omen is ruled out.
- **One file per laptop:** each laptop writes its own totals file (e.g. `totals-laptop-3.csv`, `totals-omen.csv`), and the read step adds them up. No shared file, to avoid Syncthing conflicts.
- **Titled data:** per-day totals (no titles) sync to both laptops and homelab. Titled data, if any is kept, goes to homelab only. Transport only Syncthing → homelab → restic. No new service on homelab, no cloud tracker.
- **Only alice's time counts** on both laptops.
- **Criteria, in weight order:**
  1. **Accuracy:**
     - Idle left out.
     - Sunshine-streamed sessions counted (Surface now, Omen later), with the method seeing a streamed session as foreground window plus input.
     - Auto-advance handled sensibly.
     - A VN identified by its `C:\Games\<Title>` folder rather than its exe name (can ActivityWatch record the exe path?).
  2. **Robustness:** missed runs, a crash mid-write, a reinstall or upgrade of ActivityWatch, and whether history can be restored (`/api/0/import`).
  3. **Privacy:** what is stored, and where it goes.
  4. **Setup and upkeep effort.**
- **Candidates:**
  1. ActivityWatch + weekly full export (the current draft).
  2. ActivityWatch + a query appending per-day, per-exe active minutes to a CSV, idempotent.
  3. aw-watcher-window's `exclude_title` / `exclude_titles`.
  4. An own watcher (PowerShell or AutoHotkey).
  5. Existing trackers: Playnite (re-check), ManicTime, Tockler.
  6. VN-community tools: exSTATic, LunaTranslator, and whatever else turns up.
- **Also answer:**
  - Tsukihime without general titles (an allowlist).
  - A longer idle timeout for VN exes only.
  - VNDB's length-vote fields and guidance on menus, auto mode, idle, rereads, partial routes and speed.
  - How readers count.
  - Retention given the data size.
  - The destination: a new Syncthing folder or a subfolder of `ludusavi`.
  - Whether and how to carry over the 3 days of history.

Decided after reading the findings (2026-12-02):
- **ManicTime** was looked at again at the user's request (its free edition). Workable, but no gain: see [Other trackers](#other-trackers-checked).
- **Method:** the recommended one: ActivityWatch with `privacy_filter`, and a daily per-day totals CSV. A watcher of our own is only the fallback if exe names ever collide.
- **Idle timeout:** `timeout = 600` on both laptops, so auto mode counts. VNDB vote notes say "idle over 10 min excluded".
- **Destination:** a new Syncthing folder `playtime`. It's `C:\Users\alice\playtime` on the laptops and `/mnt/hdd-4tb/media/games/saves/playtime` on homelab, which restic's `media/games/saves` path already covers, so restic needs no change.
- **Raw exports:** none kept. Take one export to the Surface's local disk (not a synced folder) before changing the configs, as the undo.
- **Rows:** every exe (no titles), not only rows that map to a VN.
- **Schedule:** at alice's sign-in (10-minute delay) and daily at noon, catching up after a missed start.
- **The 3 titled days** stay in the Surface's local database; no scrubbing.
- **Scope:** follow-up 93 covers the Surface and homelab: **done 2026-12-15**, as set up on the [service page](../services/activitywatch.md). Installing ActivityWatch on the Omen and adding it to `playtime` is follow-up 94: **done 2026-12-15**, the same way (Omen buckets `*_DESKTOP-PC`).
- **Research finished.** The remaining Unverified points (Tsukihime's title, the Omen's bucket suffix, registering the task without elevation) go into the install's pre-checks. VNDB's forum guidance stays Unverified.
