<#
.SYNOPSIS
  Writes ActivityWatch's active (not-AFK) minutes per day and per exe to totals-<host>.csv, with no
  window titles, for VNDB play-time votes (follow-up 93; docs/services/activitywatch.md).

.DESCRIPTION
  Columns: date,host,exe,vn,minutes. One row per local day per exe (and label). vn is the C:\Games\<Title>
  folder that holds a file with that exe name when exactly one does, "Tsukihime" for Tsukihime's Firefox
  window, or the label an older row already gave the exe; empty otherwise.

  Each run keeps every row older than its start day and recomputes from (newest row - Overlap days), or
  from -Since when there is no file yet, to today. A recomputed day that comes back empty keeps its old
  rows (a wiped or reinstalled database). The new file is written to %TEMP% and swapped in with
  [IO.File]::Replace, and only when its content changed, so Syncthing sees no needless versions.

  Runs as alice, no elevation, Windows PowerShell 5.1, from the scheduled task "ActivityWatch totals".
  Logs one line per run to %LOCALAPPDATA%\PlayTotals\play-totals.log. Exit code 1 on failure, but the
  task runs it through "conhost.exe --headless", which doesn't pass the exit code on: the task's
  LastTaskResult is always 0, so read the log.

.EXAMPLE
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File Write-PlayTotals.ps1 -Print -NoWrite
  Prints what it would write, writes nothing.
#>
param(
  [string]$Dir = (Join-Path $env:USERPROFILE 'playtime'),
  [int]$Overlap = 3,
  [string]$Since = '2026-11-30',
  [string]$GamesRoot = 'C:\Games',
  [string]$Server = 'http://127.0.0.1:5600/api/0',
  [switch]$Print,
  [switch]$NoWrite
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$logDir = Join-Path $env:LOCALAPPDATA 'PlayTotals'
$log = Join-Path $logDir 'play-totals.log'

function Write-RunLog([string]$msg) {
  if (-not (Test-Path -LiteralPath $logDir)) { $null = New-Item -ItemType Directory -Path $logDir }
  $lines = @(); if (Test-Path -LiteralPath $log) { $lines = @(Get-Content -LiteralPath $log | Select-Object -Last 199) }
  $lines += ('{0}  {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $inv), $msg)
  [IO.File]::WriteAllLines($log, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
}

try {
  # Buckets named exactly after this machine, so imported or synced buckets are never read.
  $hostTag = (Invoke-RestMethod "$Server/info").hostname
  $ids = @((Invoke-RestMethod "$Server/buckets/").PSObject.Properties.Name)
  $win = "aw-watcher-window_$hostTag"; $afk = "aw-watcher-afk_$hostTag"
  foreach ($b in $win, $afk) { if ($ids -notcontains $b) { throw "bucket $b not found (buckets: $($ids -join ', '))" } }
  $csv = Join-Path $Dir "totals-$hostTag.csv"
  if (-not (Test-Path -LiteralPath $Dir)) { throw "folder $Dir not found" }

  $old = @(); if (Test-Path -LiteralPath $csv) { $old = @(Import-Csv -LiteralPath $csv) }
  $parse = { param($s) [datetime]::ParseExact($s, 'yyyy-MM-dd', $inv) }

  # Days to recompute, local midnight to local midnight (each day with its own UTC offset).
  $newest = @($old | ForEach-Object { $_.date } | Sort-Object)[-1]
  $start = if ($newest) { (& $parse $newest).AddDays(-$Overlap) } else { & $parse $Since }
  $days = @(); for ($d = $start.Date; $d -le (Get-Date).Date; $d = $d.AddDays(1)) { $days += $d }
  $periods = @($days | ForEach-Object { '{0}/{1}' -f ([DateTimeOffset]$_).ToString('o'), ([DateTimeOffset]$_.AddDays(1)).ToString('o') })

  $q = @(
    "afk = flood(query_bucket(`"$afk`"));",
    "win = flood(query_bucket(`"$win`"));",
    'win = filter_period_intersect(win, filter_keyvals(afk, "status", ["not-afk"]));',
    'RETURN = merge_events_by_keys(win, ["app", "title"]);'
  )
  $body = @{ timeperiods = $periods; query = $q } | ConvertTo-Json -Depth 4
  # Assigned, not piped: PowerShell 5.1 then keeps the outer array, one element per period.
  $res = Invoke-RestMethod -Method Post "$Server/query/" -ContentType 'application/json' -Body $body
  $res = @($res)
  if ($res.Count -ne $days.Count) { throw "query returned $($res.Count) periods for $($days.Count) days" }

  # exe name -> the C:\Games\<Title> folders that hold it (the hashtable ignores case).
  $folders = @{}
  Get-ChildItem -LiteralPath $GamesRoot -Directory | ForEach-Object {
    $t = $_.Name
    Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Filter *.exe -ErrorAction SilentlyContinue |
      ForEach-Object { $folders[$_.Name] = @(@($folders[$_.Name]) + $t | Where-Object { $_ } | Sort-Object -Unique) }
  }
  $known = @{}; $old | Where-Object { $_.vn } | ForEach-Object { $known[$_.exe] = $_.vn }
  # Tsukihime's window: the watcher's label since 2026-12-14, or its real title before that.
  $tsuki = '^Tsukihime( ' + [char]0x2014 + ' Mozilla Firefox)?$'

  $new = @(for ($i = 0; $i -lt $days.Count; $i++) {
    $date = $days[$i].ToString('yyyy-MM-dd', $inv)
    @($res[$i]) | Where-Object { $_.duration -gt 0 } | ForEach-Object {
      $app = [string]$_.data.app
      $vn = if ([string]$_.data.title -cmatch $tsuki) { 'Tsukihime' }
            elseif (@($folders[$app]).Count -eq 1) { @($folders[$app])[0] }
            elseif ($known.ContainsKey($app)) { $known[$app] }
            else { '' }
      [pscustomobject]@{ exe = $app; vn = $vn; s = [double]$_.duration }
    } | Group-Object exe, vn | ForEach-Object {
      $min = [math]::Round(($_.Group | Measure-Object s -Sum).Sum / 60, 1)
      if ($min -gt 0) {
        [pscustomobject]@{ date = $date; host = $hostTag; exe = $_.Group[0].exe; vn = $_.Group[0].vn; minutes = $min.ToString('0.0', $inv) }
      }
    }
  })

  # Keep old rows before the start day, and old rows for a recomputed day that came back empty.
  $startText = $start.ToString('yyyy-MM-dd', $inv)
  $newDates = @($new | ForEach-Object { $_.date } | Sort-Object -Unique)
  $keep = @($old | Where-Object { $_.date -lt $startText -or $newDates -notcontains $_.date })
  $all = @($keep + $new | Sort-Object date, exe, vn | Select-Object date, host, exe, vn, minutes)
  if ($Print) { $all | Where-Object { $_.date -ge $startText } | ForEach-Object { '{0},{1},{2},{3},{4}' -f $_.date, $_.host, $_.exe, $_.vn, $_.minutes } }

  $text = (@($all | ConvertTo-Csv -NoTypeInformation) -join "`r`n") + "`r`n"
  $same = (Test-Path -LiteralPath $csv) -and ([IO.File]::ReadAllText($csv) -ceq $text)
  $summary = 'days {0}..{1} ({2}), rows new {3}, kept {4}, total {5}' -f $startText, (Get-Date).ToString('yyyy-MM-dd', $inv), $days.Count, $new.Count, $keep.Count, $all.Count
  if ($NoWrite) { Write-Output "not written (-NoWrite): $summary"; exit 0 }
  if ($same) { Write-RunLog "unchanged: $summary"; Write-Output "unchanged: $summary"; exit 0 }

  $tmp = Join-Path $env:TEMP "totals-$hostTag.csv.tmp"
  [IO.File]::WriteAllText($tmp, $text, (New-Object Text.UTF8Encoding($false)))
  for ($try = 1; ; $try++) {
    try {
      # [NullString]::Value, not $null: PowerShell passes $null to a .NET string as "", which Replace
      # rejects ("The path is not of a legal form"), so every run after the first failed (2026-12-15).
      if (Test-Path -LiteralPath $csv) { [IO.File]::Replace($tmp, $csv, [NullString]::Value) } else { [IO.File]::Move($tmp, $csv) }
      break
    } catch { if ($try -ge 5) { throw } ; Start-Sleep -Seconds 3 }   # Syncthing may be reading the file
  }
  Write-RunLog "written: $summary"
  Write-Output "written $csv`: $summary"
  exit 0
} catch {
  $msg = "FAILED: $($_.Exception.Message)"
  try { Write-RunLog $msg } catch { }
  Write-Output $msg
  exit 1
}
