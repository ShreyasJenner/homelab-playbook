# ActivityWatch

```
Status:     live (installed 2026-11-30)
Host:       surface, its Windows side (laptop-3), account alice only; not homelab
Exposure:   local only: 127.0.0.1:5600 on the Surface, not reachable from the tailnet
URL:        http://localhost:5600 (on the Surface only)
Config:     %LOCALAPPDATA%\activitywatch\activitywatch\<component>\ (alice's; config, data and Logs\)
Depends on: none
Verified:   2026-11-30
```

## What it's for

Counting how long each visual novel has been played on [the Surface](../hosts/surface.md). It records which window is in front and whether anyone is at the keyboard, so the totals are active time per program (`SR_En.exe` for Symphonic Rain, and so on), with idle time left out. Sessions streamed to the iPhone through [Sunshine](sunshine.md) count too. The totals are for the user's play-time votes on VNDB, which may come months or years after a VN was played. So the history has to last: record a VN's total when it's finished, and see follow-up 93 for the backup.

## Why this one

Chosen on 2026-11-30 from five options, as the easiest to set up. Ranked from easiest to hardest, the others were:
- **Playnite:** counts time only for launches that go through Playnite, so the wrapped Desktop shortcuts and Sunshine's apps would have to be repointed. It also counts idle time.
- **VN tools** (LunaTranslator, exSTATic): only worth it if already in use.
- **Logging sessions from the `ludusavi wrap` shortcuts:** one log shared by both laptops through [Syncthing](syncthing.md), but `ludusavi-setup-games.ps1` and `sunshine-sync-apps.ps1` would have to change.
- **Windows process auditing** (events 4688/4689): noisy, and the Security log overwrites old entries.

ActivityWatch needs nothing per game, sees every launch path, and leaves out idle time. In exchange it keeps separate totals on each laptop, and it records every window title, not only VNs.

How to back up the totals, and how to keep titles out, was researched on 2026-12-02 in [Recording and backing up VN play time](../research/activitywatch-play-time-backup.md). That note also re-checked the alternatives, ManicTime included, and VNDB's length-vote form. It kept ActivityWatch, adding a title filter and a daily per-day totals CSV (follow-ups 93 and 94).

## How it's set up

- **Install:** `winget install --id ActivityWatch.ActivityWatch -e --interactive`, v0.14.3. It's the Inno Setup installer from the project's GitHub release, and winget verified its hash. It installs for alice alone, under `%LOCALAPPDATA%\Programs\ActivityWatch`, and doesn't need elevation.
- **Processes:** `aw-qt` (tray), `aw-server` (the Python server, on `127.0.0.1:5600` only), `aw-watcher-window` and `aw-watcher-afk`. Buckets: `aw-watcher-window_laptop-3` and `aw-watcher-afk_laptop-3`. All verified 2026-11-30.
- **Autostart:** `ActivityWatch.lnk` in alice's Startup folder, pointing to `aw-qt.exe`. Task Manager has no entry that disables it, so it runs at each of alice's sign-ins. It doesn't run for ShreyasJenner, so time played in that account (RimWorld, for example) isn't counted.
- **Data:** under `%LOCALAPPDATA%\activitywatch\activitywatch\aw-server`. It's small: on 2026-12-02, after three days, the `aw-server` folder was 0.1 MB, and the full export (`/api/0/export`) was 37 KB, holding 229 window events and 27 AFK events. Nothing backs it up yet: restic covers homelab only. Follow-up 93 adds a daily per-day totals CSV, with no titles, in a Syncthing folder that homelab backs up. Losing it loses the history, not the games or their saves. After an ActivityWatch upgrade, run the lifetime block below once to check that old totals are still there.
- **Idle:** you count as AFK after 180 s with no keyboard or mouse input. That's the upstream default: `aw-watcher-afk\aw-watcher-afk.toml` holds only the commented defaults `#timeout = 180` and `#poll_time = 5` (verified 2026-12-02). `aw-watcher-window.toml` likewise holds only commented defaults, so titles are recorded (`#exclude_title = false`, `#exclude_titles = []`). When the timeout fires, the AFK period is dated back to the last input ([research](../research/activitywatch-play-time-backup.md#auto-advance-and-the-idle-timeout)). So **an auto-advance stretch of 3 minutes or more without a click counts nothing**, not 3 minutes. Raising it to 600 s is part of follow-up 93. Taps and clicks from the phone over Sunshine count as input. A session on the panel and one over Sunshine both counted in full on 2026-11-30: Symphonic Rain was in front for 6.2 min and active the whole time.
- **Not installed:** the Firefox web watcher. Without it, Tsukihime (tsukiweb in Firefox) counts as `firefox.exe` and can only be told apart by its window title. That title isn't known yet.
- **The Omen:** not installed there yet. Installing it, with its own totals file next to the Surface's, is follow-up 94.
- **Uninstall:** `winget uninstall --id ActivityWatch.ActivityWatch -e`. Then delete `%LOCALAPPDATA%\activitywatch` to remove the history.

### Reading the totals

The dashboard at `http://localhost:5600` shows them. The block below prints today's active minutes per program, plus Firefox windows whose title matches `tsuki` or `localhost`. Read-only, as alice. For another period, change `$s` and `$e`.

```powershell
& {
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
} 2>&1 | Tee-Object "$HOME\aw-totals.txt"
```

### One VN's lifetime total (for VNDB)

Active time for one exe since the install, with the number of days played and the first and last day. Read-only, as alice. Set `$app` to the VN's exe, as in the totals above. To vote on a single run, narrow `$s` and `$e` to that run, so rereads aren't counted. Tested 2026-11-30: `SR_En.exe: 0h 06m active, on 1 days, 2026-11-30 to 2026-11-30`.

```powershell
& {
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
} 2>&1 | Tee-Object "$HOME\aw-vn-total.txt"
```

What can make the number wrong:
- **Same exe name:** programs are told apart by exe name, not by folder. Today's VNs all have different names, but two VNs on the same engine with the same exe name (`game.exe`) would add up together. Separate them by window title.
- **Launchers and config tools** (`leylinelauncher.exe`, `CONFIG.exe`) are counted apart from their VN.
- **Sessions on the Omen** aren't recorded.
- **Auto-advance:** a stretch of 3 minutes or more without input counts nothing.

The blocks print plain text on purpose. In PowerShell 5.1, a `Select-Object` result that follows a table with different columns prints as blank lines.
