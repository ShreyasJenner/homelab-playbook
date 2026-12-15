<#
.SYNOPSIS
  Lists the games with their play time over both laptops' play-time totals files, and shows one game's
  time in detail, for a VNDB play-time vote (docs/services/activitywatch.md).

.DESCRIPTION
  Double-click Desktop\Play time.lnk (playtime.cmd, next to this file), or run "playtime" in a terminal.
  It shows two numbered lists, each game with its total and the last day it was played:
    - On this laptop: the folders in C:\Games;
    - Not on this laptop: games with recorded time whose folder isn't here (removed, or only ever on
      the other laptop).
  Type a number, or a part of a name, to see that game's time by exe, by laptop and in total, in VNDB's
  hours and minutes. Enter on its own goes back to the list, and quits from the list.

  "playtime <name>" in a terminal shows one game straight away; a part of the name that fits one game
  only is enough. -From and -To (yyyy-MM-dd, both days counted) limit everything to one playthrough.

  It reads every totals-<host>.csv in ~\playtime. Each laptop's ActivityWatch totals task writes its own
  file there (activitywatch-play-totals.ps1, installed as %LOCALAPPDATA%\PlayTotals\Write-PlayTotals.ps1),
  and Syncthing brings it to the other laptop. A game is named by its C:\Games\<Title> folder, as in the
  vn column; Tsukihime's time is under the label "Tsukihime", not its folder tsukiweb-public.

  First it runs this laptop's totals script once, as the task does, so play here up to now is counted.
  The other laptop's file is only as new as that laptop's last run (10 minutes after sign-in, and daily
  at 12:00): each file's time is printed. -NoRefresh skips that run.

  Changes nothing, except the refresh of this laptop's totals file. Run it as alice: the playtime folder
  and the totals script are in alice's profile.

.EXAMPLE
  playtime
  playtime leyline
  playtime "Symphonic Rain" -From 2026-12-01 -To 2026-12-31
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
  [string[]]$Vn,
  [string]$From = '',
  [string]$To = '',
  [switch]$NoRefresh,
  [string]$Dir = (Join-Path $env:USERPROFILE 'playtime'),
  [string]$GamesRoot = 'C:\Games',
  [string]$TotalsScript = (Join-Path $env:LOCALAPPDATA 'PlayTotals\Write-PlayTotals.ps1')
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
# A folder whose play is recorded under another label (the totals script's Tsukihime window rule).
$aliases = @{ 'tsukiweb-public' = 'Tsukihime' }

function Get-Label([string]$Name) { if ($aliases.ContainsKey($Name)) { $aliases[$Name] } else { $Name } }

# For matching part of a name: letters and digits only, so "leyline" finds "Ley-Line".
function Get-Squashed([string]$s) { ($s -replace '[^\p{L}\p{N}]', '').ToLowerInvariant() }

function Format-Days([int]$n) { if ($n -eq 1) { 'on 1 day' } else { "on $n days" } }

function Format-HM([double]$Minutes) {
  $t = [int][math]::Round($Minutes, [MidpointRounding]::AwayFromZero)   # 0.5 min is 1m, not 0m
  '{0}h {1:00}m' -f [int][math]::Floor($t / 60), ($t % 60)
}

function Get-DateArg([string]$Text, [string]$Name) {
  if (-not $Text) { return '' }
  $d = [datetime]::MinValue
  if (-not [datetime]::TryParseExact($Text, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::None, [ref]$d)) {
    throw "-$Name '$Text' isn't a date like 2026-12-31."
  }
  $d.ToString('yyyy-MM-dd', $inv)
}

function Get-Minutes($Rows) { [double](@($Rows | ForEach-Object { [double]::Parse($_.minutes, $inv) }) | Measure-Object -Sum).Sum }

function Test-InPeriod($r) { (-not $script:from -or $r.date -ge $script:from) -and (-not $script:to -or $r.date -le $script:to) }

# The game a typed name means: an exact name, else the one game it's part of. Throws otherwise.
function Find-Game([string]$Text, [string[]]$Games) {
  $t = $Text.Trim()
  $exact = @($Games | Where-Object { $_ -eq $t })
  if ($exact.Count) { return $exact[0] }
  $part = Get-Squashed $t
  $cands = @($Games | Where-Object { $part -and (Get-Squashed $_).Contains($part) })
  if ($cands.Count -eq 1) { return $cands[0] }
  if ($cands.Count -gt 1) { throw ("'$t' is part of more than one game's name: " + ($cands -join ', ') + '. Give more of it.') }
  throw "No game called '$t'."
}

# One game's time: by exe, by laptop, in total, and what may be its but isn't counted.
function Show-Game([string]$Label) {
  $sel = @($script:rows | Where-Object { $_.vn -eq $Label -and (Test-InPeriod $_) })
  ''
  "== $Label$script:period =="
  if ($sel.Count -eq 0) {
    "No play time recorded for $Label$script:period."
  } else {
    'By exe:'
    $sel | Group-Object exe | Sort-Object Name | ForEach-Object {
      $d = @($_.Group | ForEach-Object { $_.date } | Sort-Object -Unique)
      '  {0,8}  {1,-28} {2}' -f (Format-HM (Get-Minutes $_.Group)), $_.Name, (Format-Days $d.Count)
    }
    'By laptop:'
    foreach ($f in $script:files) {
      $h = $f.BaseName.Substring('totals-'.Length)
      $hr = @($sel | Where-Object { $_.host -eq $h })
      $d = @($hr | ForEach-Object { $_.date } | Sort-Object -Unique)
      '  {0,8}  {1,-28} {2}' -f (Format-HM (Get-Minutes $hr)), $h, (Format-Days $d.Count)
    }
    $days = @($sel | ForEach-Object { $_.date } | Sort-Object -Unique)
    'Total: {0} active, {1}, {2} to {3}' -f (Format-HM (Get-Minutes $sel)), (Format-Days $days.Count), $days[0], $days[-1]
  }
  # Its folder's exe names on rows without its label: the same exe name is in another folder, or it ran
  # from somewhere else. Possibly this game's time; add it by hand if so.
  $vnDir = Join-Path $GamesRoot $Label
  if (Test-Path -LiteralPath $vnDir -PathType Container) {
    $exes = @(Get-ChildItem -LiteralPath $vnDir -Recurse -File -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.Name } | Sort-Object -Unique)
    $other = @($script:rows | Where-Object { $exes -contains $_.exe -and $_.vn -ne $Label -and (Test-InPeriod $_) })
    if ($other.Count) {
      'Not counted: exes of its folder recorded without its name (the same exe name is in another'
      'folder, or it ran from somewhere else):'
      $other | Group-Object exe, vn | ForEach-Object {
        $v = $_.Group[0].vn; if (-not $v) { $v = '(no game)' }
        '  {0,8}  {1} under {2}' -f (Format-HM (Get-Minutes $_.Group)), $_.Group[0].exe, $v
      }
    }
  }
}

# The numbered lists, numbered in the order of @($Here) + @($Elsewhere).
function Show-List([string[]]$Here, [string[]]$Elsewhere) {
  $all = @($Here) + @($Elsewhere)
  $w = [math]::Max(20, [int](@($all | ForEach-Object { $_.Length }) | Measure-Object -Maximum).Maximum)
  $n = 0
  foreach ($section in @(@('On this laptop', $Here), @('Not on this laptop (time recorded)', $Elsewhere))) {
    ''
    "$($section[0]):"
    if (@($section[1]).Count -eq 0) { '  (none)' }
    foreach ($g in @($section[1])) {
      $n++
      $r = @($script:rows | Where-Object { $_.vn -eq $g -and (Test-InPeriod $_) })
      $last = if ($r.Count) { 'last ' + (@($r | ForEach-Object { $_.date } | Sort-Object)[-1]) }
              elseif ($script:period) { 'no time in these dates' } else { 'no time recorded' }
      "  {0,3}. {1,-$w}  {2,8}  {3}" -f $n, $g, (Format-HM (Get-Minutes $r)), $last
    }
  }
}

$menu = $false
try {
  $from = Get-DateArg $From 'From'; $to = Get-DateArg $To 'To'
  $period = if ($from -or $to) { ', {0} to {1}' -f $(if ($from) { $from } else { 'start' }), $(if ($to) { $to } else { 'today' }) } else { '' }
  $given = (@($Vn | Where-Object { $_ -and $_.Trim() }) -join ' ').Trim()
  # Dropping a folder or shortcut on Play time passes its path: that's no longer used, so show the list.
  $dropped = $given -match '^"?([A-Za-z]:\\|\\\\)'
  $menu = (-not $given) -or $dropped
  if (-not (Test-Path -LiteralPath $Dir -PathType Container)) {
    throw "No totals folder $Dir. Run this as alice: the playtime folder is in alice's profile."
  }

  # This laptop's file first, as the scheduled task would write it now.
  if ($NoRefresh) { $refresh = 'not refreshed (-NoRefresh)' }
  elseif (-not (Test-Path -LiteralPath $TotalsScript -PathType Leaf)) { $refresh = "not refreshed: no $TotalsScript" }
  else {
    if ($menu) { 'Updating this laptop''s totals file...' }
    $out = @(& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $TotalsScript | ForEach-Object { "$_" })
    $last = if ($out.Count) { $out[-1] } else { '(no output)' }
    $refresh = if ($LASTEXITCODE -eq 0) { "refreshed ($last)" } else { "NOT refreshed, so this laptop's newest play may be missing: $last" }
  }

  $files = @(Get-ChildItem -LiteralPath $Dir -Filter 'totals-*.csv' -File | Where-Object { $_.Name -notmatch 'sync-conflict' } | Sort-Object Name)
  $conflicts = @(Get-ChildItem -LiteralPath $Dir -File | Where-Object { $_.Name -match 'sync-conflict' })
  if ($files.Count -eq 0) { throw "No totals-*.csv in $Dir." }
  $rows = @(foreach ($f in $files) { Import-Csv -LiteralPath $f.FullName })

  $here = @(Get-ChildItem -LiteralPath $GamesRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { Get-Label $_.Name } | Sort-Object -Unique)
  $elsewhere = @($rows | ForEach-Object { $_.vn } | Where-Object { $_ } | ForEach-Object { Get-Label $_ } |
                 Sort-Object -Unique | Where-Object { $here -notcontains $_ })
  $games = @($here) + @($elsewhere)

  "This laptop's file: $refresh"
  foreach ($f in $files) { '  {0,-30} updated {1:yyyy-MM-dd HH:mm}' -f $f.Name, $f.LastWriteTime }
  if ($conflicts.Count) { 'Not read: Syncthing conflict copies in ' + $Dir + ': ' + (($conflicts | ForEach-Object { $_.Name }) -join ', ') }
  $note = 'ActivityWatch active time: idle over 10 min excluded (over 3 min before 2026-12-14).'

  if (-not $menu) {
    Show-Game (Find-Game $given $games)
    ''
    $note
    exit 0
  }

  if ($dropped) { ''; 'Dropping a folder or shortcut here is no longer used: pick the game from the list.' }
  while ($true) {
    if ($period) { ''; 'Counting only {0} to {1}.' -f $(if ($from) { $from } else { 'the start' }), $(if ($to) { $to } else { 'today' }) }
    Show-List $here $elsewhere
    ''
    $ans = (Read-Host 'Number or part of a name (Enter on its own quits)').Trim()
    if (-not $ans) { break }
    try {
      if ($ans -match '^\d+$') {
        $i = [int]$ans
        if ($i -lt 1 -or $i -gt $games.Count) { throw "No number $i in the list." }
        $label = $games[$i - 1]
      } else { $label = Find-Game $ans $games }
      Show-Game $label
      ''
      $note
    } catch { ''; $_.Exception.Message }
    ''
    $null = Read-Host 'Enter for the list'
  }
  exit 0
} catch {
  "playtime: $($_.Exception.Message)"
  if ($menu) { $null = Read-Host 'Enter to close' }
  exit 1
}
