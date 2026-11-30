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

Counting how long each visual novel has been played on [the Surface](../hosts/surface.md). It records which window is in front and whether anyone is at the keyboard, so the totals are active time per program (`SR_En.exe` for Symphonic Rain, and so on), with idle time left out. Sessions streamed to the iPhone through [Sunshine](sunshine.md) count too.

## Why this one

Chosen on 2026-11-30 from five options, as the easiest to set up. Ranked from easiest to hardest, the others were:
- **Playnite:** counts time only for launches that go through Playnite, so the wrapped Desktop shortcuts and Sunshine's apps would have to be repointed. It also counts idle time.
- **VN tools** (LunaTranslator, exSTATic): only worth it if already in use.
- **Logging sessions from the `ludusavi wrap` shortcuts:** one log shared by both laptops through [Syncthing](syncthing.md), but `ludusavi-setup-games.ps1` and `sunshine-sync-apps.ps1` would have to change.
- **Windows process auditing** (events 4688/4689): noisy, and the Security log overwrites old entries.

ActivityWatch needs nothing per game, sees every launch path, and leaves out idle time. In exchange it keeps separate totals on each laptop, and it records every window title, not only VNs.

## How it's set up

- **Install:** `winget install --id ActivityWatch.ActivityWatch -e --interactive`, v0.14.3. It's the Inno Setup installer from the project's GitHub release, and winget verified its hash. It installs for alice alone, under `%LOCALAPPDATA%\Programs\ActivityWatch`, and doesn't need elevation.
- **Processes:** `aw-qt` (tray), `aw-server` (the Python server, on `127.0.0.1:5600` only), `aw-watcher-window` and `aw-watcher-afk`. Buckets: `aw-watcher-window_laptop-3` and `aw-watcher-afk_laptop-3`. All verified 2026-11-30.
- **Autostart:** `ActivityWatch.lnk` in alice's Startup folder, pointing to `aw-qt.exe`. Task Manager has no entry that disables it, so it runs at each of alice's sign-ins. It doesn't run for ShreyasJenner, so time played in that account (RimWorld, for example) isn't counted.
- **Data:** under `%LOCALAPPDATA%\activitywatch\activitywatch\aw-server`. Nothing backs it up: restic covers homelab only. Losing it loses the history, not the games or their saves.
- **Idle:** you count as AFK after 180 s with no keyboard or mouse input. That's the upstream default, `timeout` in `aw-watcher-afk\aw-watcher-afk.toml`, and it hasn't been read on the host. So **auto-advance stops counting after 3 minutes** unless you click. Taps and clicks from the phone over Sunshine count as input. A session on the panel and one over Sunshine both counted in full on 2026-11-30: Symphonic Rain was in front for 6.2 min and active the whole time.
- **Not installed:** the Firefox web watcher. Without it, Tsukihime (tsukiweb in Firefox) counts as `firefox.exe` and can only be told apart by its window title. That title isn't known yet.
- **The Omen:** not installed there. Its totals would be separate.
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

The block prints plain text on purpose. In PowerShell 5.1, a `Select-Object` result that follows a table with different columns prints as blank lines.
