<#
.SYNOPSIS
  Prints how long one VN has been played, added up over both laptops' play-time totals files, for a
  VNDB play-time vote (docs/services/activitywatch.md).

.DESCRIPTION
  The easy way in is playtime.cmd, next to this file: drag the VN's folder onto it, or double-click it
  and drag the folder or the VN's Desktop shortcut into the window, or run "playtime <folder, shortcut
  or name>". Add -From and -To (yyyy-MM-dd, both days counted) to count one playthrough only.

  It reads every totals-<host>.csv in ~\playtime. Each laptop's ActivityWatch totals task writes its own
  file there (activitywatch-play-totals.ps1, installed as %LOCALAPPDATA%\PlayTotals\Write-PlayTotals.ps1),
  and Syncthing brings it to the other laptop. It adds up the rows whose vn column is this VN, and
  prints them by exe and by laptop, with a total in VNDB's hours and minutes.

  First it runs this laptop's totals script once, as the task does, so play here up to now is counted.
  The other laptop's file is only as new as that laptop's last run (10 minutes after sign-in, and daily
  at 12:00): each file's time is printed. -NoRefresh skips that run.

  A VN is named by its C:\Games\<Title> folder, as in the vn column. It can be given as:
    - the folder, or any file in it, even once the folder has been removed;
    - a shortcut, plain or "ludusavi wrap": the first C:\Games path after "--" names the folder, so a
      shortcut that wraps a script (RimWorld's wait script, Tsukihime's session script) works too;
    - the folder's name, the vn label of a VN that's been removed, or a part of either that matches
      one VN only.
  Tsukihime's time is recorded under the label "Tsukihime", not its folder tsukiweb-public.

  Changes nothing, except the refresh of this laptop's totals file. Run it as alice: the playtime folder
  and the totals script are in alice's profile.

.EXAMPLE
  playtime "Symphonic Rain"
  playtime "$HOME\Desktop\Tsukihime.lnk" -From 2026-12-12 -To 2026-12-31
  powershell -NoProfile -ExecutionPolicy Bypass -File .\activitywatch-vn-time.ps1 leyline -NoRefresh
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
$GamesRoot = [IO.Path]::GetFullPath($GamesRoot).TrimEnd('\')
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

# C:\Games\<name>\... -> <name>; $null for a path outside C:\Games. The folder needn't exist any more.
function Get-GamesFolderName([string]$Path) {
  try { $full = [IO.Path]::GetFullPath($Path.Trim()).TrimEnd('\') } catch { return $null }
  if (-not $full.StartsWith($GamesRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { return $null }
  $full.Substring($GamesRoot.Length + 1).Split('\')[0]
}

# Turns a folder, file, shortcut or name into the name to look up. Throws with a message for the user.
function Resolve-VnInput([string]$Item) {
  # No quotes at all: on a command line, a quoted path ending in \ keeps its closing quote.
  $g = ($Item -replace '"', '').Trim().TrimEnd('\')
  if (-not $g) { throw 'No VN given.' }
  if ($g.IndexOfAny([IO.Path]::GetInvalidPathChars()) -ge 0) { throw "Not a path or a name: $g" }
  if (-not [IO.Path]::IsPathRooted($g)) { return $g }

  if ($g -like '*.lnk') {
    if (-not (Test-Path -LiteralPath $g -PathType Leaf)) { throw "Not found: $g" }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($g)
    if ([IO.Path]::GetFileName($s.TargetPath) -ieq 'ludusavi.exe') {
      $a = [string]$s.Arguments
      $m = [regex]::Match($a, '(^|\s)wrap\s.*?\s--\s')
      if (-not $m.Success) { throw "$g runs Ludusavi, but not as a wrapped game." }
      # The first quoted C:\Games path after "--": the game's exe, or -GameDir for a wrapped script.
      foreach ($q in [regex]::Matches($a.Substring($m.Index + $m.Length), '"([^"]+)"')) {
        $n = Get-GamesFolderName $q.Groups[1].Value
        if ($n) { return $n }
      }
      if ($a -match '--name\s+"([^"]+)"') { return $Matches[1] }
      throw "$g wraps nothing in $GamesRoot and has no --name."
    }
    $n = Get-GamesFolderName $s.TargetPath
    if ($n) { return $n }
    throw "$g points at '$($s.TargetPath)', which isn't in $GamesRoot."
  }
  if ([IO.Path]::GetFileName($g) -ieq 'ludusavi.exe') {
    throw ("That's Ludusavi itself: Windows passed the wrapped shortcut's target, not the shortcut. " +
      "Drag the VN's folder onto playtime instead, or open playtime and drag the shortcut into its window.")
  }
  $n = Get-GamesFolderName $g
  if ($n) { return $n }
  throw "$g isn't in $GamesRoot. Give the VN's folder there, its shortcut, or its name."
}

function Get-DateArg([string]$Text, [string]$Name) {
  if (-not $Text) { return '' }
  $d = [datetime]::MinValue
  if (-not [datetime]::TryParseExact($Text, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::None, [ref]$d)) {
    throw "-$Name '$Text' isn't a date like 2026-12-31."
  }
  $d.ToString('yyyy-MM-dd', $inv)
}

try {
  $items = @($Vn | Where-Object { $_ -and $_.Trim() })
  if ($items.Count -eq 0) { throw 'No VN given. Drag its folder or shortcut onto playtime, or run: playtime "<name>"' }
  if ($items.Count -gt 1 -and $items[0].Trim('"') -match '^[A-Za-z]:\\|^\\\\') { throw 'One VN at a time.' }
  $given = $items -join ' '   # an unquoted name with spaces arrives as several words
  $from = Get-DateArg $From 'From'; $to = Get-DateArg $To 'To'
  $name = Resolve-VnInput $given
  if (-not (Test-Path -LiteralPath $Dir -PathType Container)) {
    throw "No totals folder $Dir. Run this as alice: the playtime folder is in alice's profile."
  }

  # This laptop's file first, as the scheduled task would write it now.
  if ($NoRefresh) { $refresh = 'not refreshed (-NoRefresh)' }
  elseif (-not (Test-Path -LiteralPath $TotalsScript -PathType Leaf)) { $refresh = "not refreshed: no $TotalsScript" }
  else {
    $out = @(& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $TotalsScript | ForEach-Object { "$_" })
    $last = if ($out.Count) { $out[-1] } else { '(no output)' }
    $refresh = if ($LASTEXITCODE -eq 0) { "refreshed ($last)" } else { "NOT refreshed, so this laptop's newest play may be missing: $last" }
  }

  $files = @(Get-ChildItem -LiteralPath $Dir -Filter 'totals-*.csv' -File | Where-Object { $_.Name -notmatch 'sync-conflict' } | Sort-Object Name)
  $conflicts = @(Get-ChildItem -LiteralPath $Dir -File | Where-Object { $_.Name -match 'sync-conflict' })
  if ($files.Count -eq 0) { throw "No totals-*.csv in $Dir." }
  $rows = @(foreach ($f in $files) { Import-Csv -LiteralPath $f.FullName })

  # Which label to add up: the name as given, else the one recorded VN or folder it's part of.
  $label = Get-Label $name
  $known = @(@($rows | ForEach-Object { $_.vn } | Where-Object { $_ }) +
             @(Get-ChildItem -LiteralPath $GamesRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) |
             ForEach-Object { Get-Label $_ } | Sort-Object -Unique)
  if ($known -notcontains $label) {
    $part = Get-Squashed $name
    $cands = @($known | Where-Object { $part -and (Get-Squashed $_).Contains($part) })
    if ($cands.Count -eq 1) { $label = $cands[0] }
    elseif ($cands.Count -gt 1) { throw ("'$name' is part of more than one VN's name: " + ($cands -join ', ') + '. Give more of it.') }
    else { throw ("No VN called '$name'. Known: " + ($known -join ', ')) }
  }

  $inPeriod = { param($r) (-not $from -or $r.date -ge $from) -and (-not $to -or $r.date -le $to) }
  $sel = @($rows | Where-Object { $_.vn -eq $label -and (& $inPeriod $_) })
  $mins = { param($r) [double]::Parse($r.minutes, $inv) }
  $sum = { param($rs) [double](@($rs | ForEach-Object { & $mins $_ }) | Measure-Object -Sum).Sum }
  $period = if ($from -or $to) { ', {0} to {1}' -f $(if ($from) { $from } else { 'start' }), $(if ($to) { $to } else { 'today' }) } else { '' }

  "== $label$period =="
  "This laptop's file: $refresh"
  foreach ($f in $files) { '  {0,-30} updated {1:yyyy-MM-dd HH:mm}' -f $f.Name, $f.LastWriteTime }
  ''
  if ($sel.Count -eq 0) {
    "No play time recorded for $label$period."
  } else {
    'By exe:'
    $sel | Group-Object exe | Sort-Object Name | ForEach-Object {
      $d = @($_.Group | ForEach-Object { $_.date } | Sort-Object -Unique)
      '  {0,8}  {1,-28} {2}' -f (Format-HM (& $sum $_.Group)), $_.Name, (Format-Days $d.Count)
    }
    'By laptop:'
    foreach ($f in $files) {
      $h = $f.BaseName.Substring('totals-'.Length)
      $hr = @($sel | Where-Object { $_.host -eq $h })
      $d = @($hr | ForEach-Object { $_.date } | Sort-Object -Unique)
      '  {0,8}  {1,-28} {2}' -f (Format-HM (& $sum $hr)), $h, (Format-Days $d.Count)
    }
    $days = @($sel | ForEach-Object { $_.date } | Sort-Object -Unique)
    ''
    'Total: {0} active, {1}, {2} to {3}' -f (Format-HM (& $sum $sel)), (Format-Days $days.Count), $days[0], $days[-1]
  }

  # Time that may be this VN's but isn't counted: its exe names on rows without its label.
  $vnDir = Join-Path $GamesRoot $label
  if (Test-Path -LiteralPath $vnDir -PathType Container) {
    $exes = @(Get-ChildItem -LiteralPath $vnDir -Recurse -File -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.Name } | Sort-Object -Unique)
    $other = @($rows | Where-Object { $exes -contains $_.exe -and $_.vn -ne $label -and (& $inPeriod $_) })
    if ($other.Count) {
      ''
      'Not counted: exes of this folder recorded without its label (the same exe name is in another'
      'folder, or it ran from somewhere else):'
      $other | Group-Object exe, vn | ForEach-Object {
        $v = $_.Group[0].vn; if (-not $v) { $v = '(no VN)' }
        '  {0,8}  {1} under {2}' -f (Format-HM (& $sum $_.Group)), $_.Group[0].exe, $v
      }
    }
  }
  if ($conflicts.Count) {
    ''
    'Not read: Syncthing conflict copies in ' + $Dir + ': ' + (($conflicts | ForEach-Object { $_.Name }) -join ', ')
  }
  ''
  'ActivityWatch active time: idle over 10 min excluded (over 3 min before 2026-12-14).'
  exit 0
} catch {
  "playtime: $($_.Exception.Message)"
  exit 1
}
