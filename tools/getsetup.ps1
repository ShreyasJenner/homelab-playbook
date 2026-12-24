<#
.SYNOPSIS
  Copies a game's setup (one file or a folder) from homelab to this laptop over SFTP, then checks
  every file's SHA-256 against the server's copy.

.DESCRIPTION
  The easy way in is getsetup.cmd, next to this file: run "getsetup" in a terminal (or double-click it).
  "getsetup <part of a name>" starts with a search.

  Setups are looked for in two places on the 4 TB disk (-Roots): media/games/setups and backup/vns.
  To pick one:
    - type part of a name to search both, down to 4 folders deep. It matches letters and digits
      only, so "leyline" finds "Ley-Line". It finds folders, and files that look like setups (.exe .msi
      .zip .7z .rar .iso), plus anything directly in a location;
    - or browse: a number opens that folder (a file's number picks the file), d<number> picks that
      entry as it is, d picks the folder you're in, .. goes back.
  Every pick is confirmed, with its size, before anything is copied.

  Then:
    1. It asks where to put it: Enter for ~\Downloads, a folder path (typed, or dragged into the window),
       or b for a folder picker. A missing folder is created. The setup lands in <folder>\<its name>.
    2. It checks the drive has room for what's still missing.
    3. It downloads with sftp's "reget -R", which resumes: a complete file is skipped, and a partial one
       carries on where it stopped. After a dropped connection or Ctrl+C, run it again with the same
       choices.
    4. It hashes every file on homelab and on this laptop at the same time, and compares them. If
       any file is missing, the wrong size or has a different hash, it offers to delete just those and
       download them again (up to 3 rounds). Local files the server doesn't have are listed, never deleted.
       homelab keeps its hashes in ~/.cache/getsetup/, so a second copy of the same setup only
       hashes there the files whose size, mtime or ctime changed. Hashing over 30 GB there takes ~12 minutes.

  It needs the "homelab" SSH alias and a key that logs in without a prompt, as every laptop
  account has. It writes a transcript to ~\paste-out\getsetup-<timestamp>.txt. sftp's progress bar isn't
  in the transcript.

.EXAMPLE
  getsetup
  getsetup leyline
  getsetup "Symphonic Rain" -Destination D:\Setups
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
  [string[]]$Name,
  [string]$Destination,
  [string]$SshHost  = 'homelab',
  [string]$DiskRoot = '/mnt/hdd-4tb',
  [string[]]$Roots  = @('media/games/setups', 'backup/vns')
)

$ErrorActionPreference = 'Stop'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$query = (($Name | Where-Object { $_ -and $_.Trim() }) -join ' ').Trim()
$Roots = @($Roots | ForEach-Object { $_.Trim('/') } | Where-Object { $_ })

# ---------- helpers ----------

function ConvertTo-Arg([string]$a) {
  # Windows argv quoting: double backslashes before a quote, escape the quote, wrap in quotes.
  $a = $a -replace '(\\*)"', '$1$1\"'
  $a = $a -replace '(\\+)$', '$1$1'
  '"' + $a + '"'
}

# A bash single-quoted string.
function ConvertTo-BashQuoted([string]$s) { "'" + ($s -replace "'", "'\''") + "'" }

function ConvertFrom-B64([string]$s) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($s)) }

# Runs a bash script on homelab and returns its stdout. The script travels base64-encoded, so no
# name in it needs quoting for ssh or Windows, and every script prints only ASCII (names come back
# base64-encoded). Its stderr goes straight to the console.
function Start-Remote([string]$Script) {
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Script -replace "`r", '')))
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = 'ssh.exe'
  $psi.Arguments = (@('-o', 'BatchMode=yes', $SshHost, "echo $b64 | base64 -d | bash") | ForEach-Object { ConvertTo-Arg $_ }) -join ' '
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $p = [Diagnostics.Process]::Start($psi)
  [pscustomobject]@{ Process = $p; Out = $p.StandardOutput.ReadToEndAsync() }
}
function Wait-Remote($r, [string]$what) {
  $out = $r.Out.Result
  $r.Process.WaitForExit()
  $c = $r.Process.ExitCode
  if ($c -eq 255) { throw "Couldn't log in to $SshHost without a prompt (exit 255). Check that 'ssh $SshHost' works; see the runbook 'Can't SSH into homelab'." }
  if ($c -ne 0) { throw "$what failed on $SshHost (exit $c); see above." }
  @($out -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
function Invoke-Remote([string]$Script, [string]$what) { Wait-Remote (Start-Remote $Script) $what }

$cdDisk = "cd -- $(ConvertTo-BashQuoted $DiskRoot) || { echo 'getsetup: no $DiskRoot (is the 4 TB disk mounted?)' >&2; exit 3; }"

function Format-Size($b) {
  if ($null -eq $b) { return '' }
  $b = [double]$b
  if ($b -ge 1GB) { return '{0:N1} GB' -f ($b / 1GB) }
  if ($b -ge 1MB) { return '{0:N0} MB' -f ($b / 1MB) }
  return '{0:N0} KB' -f ($b / 1KB)
}

function New-Entry([string]$path, [bool]$isDir, $size) {
  [pscustomobject]@{ Path = $path; Name = ($path -split '/')[-1]; IsDir = $isDir; Size = $size }
}

function Format-Entry($e, [string]$shown) {
  if (-not $shown) { $shown = $e.Name }
  $s = $shown + $(if ($e.IsDir) { '/' } else { '' })
  if ($null -ne $e.Size) { $s += "  ($(Format-Size $e.Size))" }
  $s
}

# For matching part of a name: letters and digits only, so "leyline" finds "Ley-Line".
function Get-Key([string]$s) { ($s.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]', '') }

# Sizes (du -sb) for a list of entries, filled in place.
function Add-Sizes($entries) {
  $entries = @($entries)
  if ($entries.Count -eq 0) { return }
  $paths = ($entries | ForEach-Object { ConvertTo-BashQuoted $_.Path }) -join ' '
  $lines = @(Invoke-Remote "$cdDisk`nfor p in $paths; do s=`$(du -sb -- `"`$p`" | cut -f1); echo `"`${s:-0}`"; done" 'Reading sizes')
  for ($i = 0; $i -lt $entries.Count -and $i -lt $lines.Count; $i++) { $entries[$i].Size = [int64]$lines[$i] }
}

# What's directly in one folder, with sizes.
function Get-Children([string]$dir) {
  $lines = @(Invoke-Remote @"
$cdDisk
cd -- $(ConvertTo-BashQuoted $dir) || exit 4
for f in *; do
  [ -e "`$f" ] || continue
  if [ -d "`$f" ]; then t=d; else t=f; fi
  printf '%s\t%s\t%s\n' "`$t" "`$(du -sb -- "`$f" | cut -f1)" "`$(printf %s "`$f" | base64 -w0)"
done
"@ "Listing $dir")
  @(foreach ($l in $lines) {
    $f = $l -split "`t"
    if ($f.Count -eq 3) { New-Entry ($dir + '/' + (ConvertFrom-B64 $f[2])) ($f[0] -eq 'd') ([int64]$f[1]) }
  })
}

# The search index, read once: every folder down to 4 deep in each location, files that look like
# setups, and anything directly in a location. One NUL-separated list, base64-encoded as a whole.
$script:index = $null
$script:missingRoots = @()
function Get-Index {
  if ($null -ne $script:index) { return $script:index }
  $rootList = ($Roots | ForEach-Object { ConvertTo-BashQuoted $_ }) -join ' '
  $lines = @(Invoke-Remote @"
$cdDisk
for r in $rootList; do
  if [ ! -d "`$r" ]; then printf 'x/%s\0' "`$r"; continue; fi
  find "`$r" -mindepth 1 -maxdepth 1 -printf '%y/%p\0'
  find "`$r" -mindepth 2 -maxdepth 4 \( -type d -o -iname '*.exe' -o -iname '*.msi' -o -iname '*.zip' -o -iname '*.7z' -o -iname '*.rar' -o -iname '*.iso' \) -printf '%y/%p\0'
done | base64 -w0
echo
"@ 'Reading the list of setups')
  $text = if ($lines.Count) { ConvertFrom-B64 ($lines -join '') } else { '' }
  $script:index = New-Object System.Collections.ArrayList
  foreach ($item in ($text -split "`0")) {
    if ($item.Length -lt 3) { continue }
    $type = $item.Substring(0, 1); $path = $item.Substring(2)
    if ($type -eq 'x') { $script:missingRoots += $path; continue }
    [void]$script:index.Add((New-Entry $path ($type -eq 'd') $null))
  }
  $script:index
}

# Search results: entries whose own name contains the text, without those inside another result.
function Find-Setups([string]$text) {
  $k = Get-Key $text
  if (-not $k) { throw "'$text' has no letters or digits to search for." }
  $hits = @(Get-Index | Where-Object { (Get-Key $_.Name).Contains($k) } | Sort-Object Path)
  $kept = New-Object System.Collections.ArrayList
  foreach ($h in $hits) {
    $inside = $false
    foreach ($o in $kept) { if ($h.Path.StartsWith($o.Path + '/')) { $inside = $true; break } }
    if (-not $inside) { [void]$kept.Add([pscustomobject]@{ Path = $h.Path; Name = $h.Name; IsDir = $h.IsDir; Size = $null }) }
  }
  $kept   # unrolled: callers wrap it in @()
}

# Asks to confirm a pick. Returns the entry, or $null.
function Confirm-Pick($e) {
  if ($null -eq $e.Size) { Add-Sizes @($e) }
  $a = (Read-Host ("Copy {0}? (Y/n)" -f (Format-Entry $e $e.Path))).Trim()
  if ($a -eq 'n') { return $null }
  $e
}

# One page of choices. Returns 'quit', 'back', @{ Search = text }, @{ Open = entry } or @{ Pick = entry }.
function Read-Choice($entries, [string]$prompt, [bool]$canBack, $here) {
  $a = (Read-Host $prompt).Trim()
  if (-not $a) { return 'quit' }
  if ($a -eq '..') { if ($canBack) { return 'back' } ; Write-Host '  Already at the top.'; return $null }
  if ($a -eq 'd') { if ($here) { return @{ Pick = $here } } ; Write-Host '  Pick an entry: d<number>.'; return $null }
  if ($a -match '^(d?)\s*(\d+)$') {
    $i = [int]$Matches[2]
    if ($i -lt 1 -or $i -gt $entries.Count) { Write-Host "  No number $i in the list."; return $null }
    $e = $entries[$i - 1]
    if ($Matches[1] -or -not $e.IsDir) { return @{ Pick = $e } }
    return @{ Open = $e }
  }
  @{ Search = $a }
}

function Show-Entries($entries, [string]$base) {
  $w = [Math]::Max(2, "$($entries.Count)".Length)
  for ($i = 0; $i -lt $entries.Count; $i++) {
    $e = $entries[$i]
    $shown = if ($base) { $e.Name } else { $e.Path }
    Write-Host ("  {0,$w}. {1}" -f ($i + 1), (Format-Entry $e $shown))
  }
}

# Search results, until a pick or back. Returns the entry, 'back' or 'quit'.
function Select-FromSearch([string]$text) {
  $hits = @(Find-Setups $text)
  if ($hits.Count -eq 0) { Write-Host "  Nothing has '$text' in its name."; return 'back' }
  $shown = @($hits | Select-Object -First 40)
  Add-Sizes $shown
  while ($true) {
    Write-Host ''
    Write-Host ("Found {0} for '{1}'{2}:" -f $hits.Count, $text, $(if ($hits.Count -gt 40) { ', showing the first 40 (give more of the name)' } else { '' }))
    Show-Entries $shown ''
    $c = Read-Choice $shown 'Number (a folder opens, a file is picked), d<number> to pick, .. back, other text searches again, Enter quits' $true $null
    if ($null -eq $c) { continue }
    if ($c -is [string]) { return $c }
    if ($c.Search) { return (Select-FromSearch $c.Search) }
    if ($c.Open) { $r = Select-FromFolder $c.Open.Path; if ($r -eq 'back') { continue } ; return $r }
    $p = Confirm-Pick $c.Pick
    if ($p) { return $p }
  }
}

# Browsing one folder, until a pick or back. Returns the entry, 'back' or 'quit'.
function Select-FromFolder([string]$dir) {
  Write-Host "  Reading $dir..."
  $entries = @(Get-Children $dir)
  $here = New-Entry $dir $true (($entries | Measure-Object -Property Size -Sum).Sum)
  while ($true) {
    Write-Host ''
    Write-Host "$dir/  ($(Format-Size $here.Size))"
    if ($entries.Count) { Show-Entries $entries $dir } else { Write-Host '  (empty)' }
    $c = Read-Choice $entries 'Number (a folder opens, a file is picked), d<number> to pick, d for this folder, .. back, text searches, Enter quits' $true $here
    if ($null -eq $c) { continue }
    if ($c -is [string]) { return $c }
    if ($c.Search) { $r = Select-FromSearch $c.Search; if ($r -eq 'back') { continue } ; return $r }
    if ($c.Open) { $r = Select-FromFolder $c.Open.Path; if ($r -eq 'back') { continue } ; return $r }
    $p = Confirm-Pick $c.Pick
    if ($p) { return $p }
  }
}

# The top: the locations. Returns the entry, or $null to quit.
function Select-Setup([string]$firstSearch) {
  $null = Get-Index
  if ($script:missingRoots.Count) { Write-Host ("  Not on {0}: {1}" -f $SshHost, ($script:missingRoots -join ', ')) }
  $tops = @($Roots | Where-Object { $script:missingRoots -notcontains $_ } | ForEach-Object { New-Entry $_ $true $null })
  if ($tops.Count -eq 0) { throw "None of the locations is on $SshHost`: $($Roots -join ', ')." }
  if ($firstSearch) {
    $r = Select-FromSearch $firstSearch
    if ($r -isnot [string]) { return $r }
    if ($r -eq 'quit') { return $null }
  }
  while ($true) {
    Write-Host ''
    Write-Host 'Where the setups are:'
    Show-Entries $tops ''
    $c = Read-Choice $tops 'Number to open, text searches all of them, Enter quits' $false $null
    if ($null -eq $c) { continue }
    if ($c -is [string]) { if ($c -eq 'quit') { return $null } ; continue }
    $r = if ($c.Search) { Select-FromSearch $c.Search } elseif ($c.Open) { Select-FromFolder $c.Open.Path } else { Confirm-Pick $c.Pick }
    if ($null -eq $r -or $r -eq 'back') { continue }
    if ($r -eq 'quit') { return $null }
    return $r
  }
}

# Every file under a local copy, as relative path (with \) -> length.
function Get-LocalFiles([string]$target, [bool]$isDir) {
  $map = @{}
  if ($isDir) {
    if (Test-Path -LiteralPath $target -PathType Container) {
      $root = (Get-Item -LiteralPath $target).FullName.TrimEnd('\') + '\'
      Get-ChildItem -LiteralPath $target -Recurse -File -Force | ForEach-Object { $map[$_.FullName.Substring($root.Length)] = $_.Length }
    }
  } elseif (Test-Path -LiteralPath $target -PathType Leaf) {
    $map[(Split-Path -Leaf $target)] = (Get-Item -LiteralPath $target).Length
  }
  $map
}

function Read-Destination([string]$default) {
  while ($true) {
    $a = (Read-Host "Where to? Enter for $default, a folder path, or b to browse").Trim().Trim('"')
    if (-not $a) { return $default }
    if ($a -eq 'b') {
      Add-Type -AssemblyName System.Windows.Forms
      $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
      $dlg.Description = 'Where to put the game setup'
      $dlg.SelectedPath = $default
      $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
      try {
        if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.SelectedPath }
      } finally { $owner.Dispose(); $dlg.Dispose() }
      Write-Host '  Nothing picked.'
      continue
    }
    $a = [Environment]::ExpandEnvironmentVariables($a)
    if ($a -match '^~(\\|/|$)') { $a = $HOME + $a.Substring(1) }
    if (-not [IO.Path]::IsPathRooted($a)) { Write-Host '  Give a full path, such as D:\Setups.'; continue }
    return $a
  }
}

function Split-Remote([string]$path) {
  $i = $path.LastIndexOf('/')
  if ($i -lt 0) { return [pscustomobject]@{ Parent = $DiskRoot; Leaf = $path } }
  [pscustomobject]@{ Parent = $DiskRoot + '/' + $path.Substring(0, $i); Leaf = $path.Substring($i + 1) }
}

# Hashes every file of a setup on homelab. Hashes are kept in ~/.cache/getsetup/<sha256 of the
# setup's path>.tsv there, one line per file with its size, mtime and ctime. A file whose three still
# match reuses its hash; any other file is hashed again. Prints hash, size, base64 path and c (from the
# cache) or h (hashed now). A failed hash (an unreadable file) prints "unreadable" and isn't cached.
function Get-HashScript($setup) {
  $sp = Split-Remote $setup.Path
  "cd -- $(ConvertTo-BashQuoted $sp.Parent) || exit 3`nn=$(ConvertTo-BashQuoted $sp.Leaf)`n" + @'
[ -e "$n" ] || { echo "getsetup: $n is gone from the server" >&2; exit 4; }
cache=
if mkdir -p "$HOME/.cache/getsetup" 2>/dev/null; then
  cache="$HOME/.cache/getsetup/$(printf %s "$PWD/$n" | sha256sum | cut -d' ' -f1).tsv"
fi
declare -A old
if [ -n "$cache" ] && [ -f "$cache" ]; then
  while IFS=$'\t' read -r h s m z b; do old["$b"]="$h $s $m $z"; done < "$cache"
fi
new=/dev/null
if [ -n "$cache" ]; then new="$cache.new.$$"; : > "$new" || new=/dev/null; fi
find "$n" -type f -print0 | sort -z | while IFS= read -r -d '' f; do
  read -r s m z < <(stat -c '%s %Y %Z' -- "$f")
  b=$(printf %s "$f" | base64 -w0)
  o=${old[$b]}
  if [ -n "$o" ] && [ "${o#* }" = "$s $m $z" ]; then h=${o%% *}; how=c
  else h=$(sha256sum < "$f" | cut -d' ' -f1); how=h; fi
  if [ -n "$h" ]; then printf '%s\t%s\t%s\t%s\t%s\n' "$h" "$s" "$m" "$z" "$b" >> "$new"; fi
  printf '%s\t%s\t%s\t%s\n' "${h:-unreadable}" "$s" "$b" "$how"
done
if [ "$new" != /dev/null ]; then mv -f -- "$new" "$cache"; fi
exit 0
'@
}

function Invoke-Download($setup, [string]$dest) {
  # sftp's parser: in double quotes, ? [ * are literal; a name with " or \ was refused earlier.
  $sp = Split-Remote $setup.Path
  $lines = @(
    'progress',
    ('lcd "{0}"' -f ($dest -replace '\\', '/')),
    ('cd "{0}"' -f $sp.Parent),
    ('reget -R "{0}"' -f $sp.Leaf)
  )
  $batch = Join-Path $env:TEMP "getsetup-$stamp.sftp"
  [IO.File]::WriteAllText($batch, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
  try {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'sftp.exe'
    $psi.Arguments = (@('-b', $batch, $SshHost) | ForEach-Object { ConvertTo-Arg $_ }) -join ' '
    $psi.UseShellExecute = $false   # same console, so sftp draws its progress bar
    $p = [Diagnostics.Process]::Start($psi)
    $p.WaitForExit()
    $p.ExitCode
  } finally { Remove-Item -LiteralPath $batch -ErrorAction SilentlyContinue }
}

# Compares the server's hashes with the local copy's. Returns the problem files.
function Test-Copy($setup, [string]$target) {
  Write-Host ''
  Write-Host 'Checking: hashing every file here, and on homelab where its cache has no hash...'
  $remoteJob = Start-Remote (Get-HashScript $setup)

  $local = Get-LocalFiles $target $setup.IsDir
  $prefix = $setup.Name + '/'
  $localHash = @{}
  $total = [double](($local.Values | Measure-Object -Sum).Sum)
  $done = 0.0
  foreach ($rel in @($local.Keys | Sort-Object)) {
    $path = if ($setup.IsDir) { Join-Path $target $rel } else { $target }
    Write-Progress -Activity 'Hashing the local copy' -Status $rel -PercentComplete ([int](100 * $done / [Math]::Max([double]$total, [double]1)))
    try { $localHash[$rel] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }
    catch { $localHash[$rel] = "unreadable: $($_.Exception.Message)" }
    $done += $local[$rel]
  }
  Write-Progress -Activity 'Hashing the local copy' -Completed

  Write-Host '  Waiting for homelab to finish hashing...'
  $lines = @(Wait-Remote $remoteJob 'Hashing')
  $cached = @($lines | Where-Object { $_ -match "`tc$" }).Count
  Write-Host ("  homelab: {0} hash(es) from its cache, {1} hashed now." -f $cached, ($lines.Count - $cached))

  $bad = New-Object System.Collections.ArrayList
  $seen = @{}
  $ok = 0; $okBytes = 0.0
  foreach ($line in $lines) {
    $f = $line -split "`t"
    if ($f.Count -ne 4) { continue }
    $remotePath = ConvertFrom-B64 $f[2]
    $rel = if ($setup.IsDir) { $remotePath.Substring($prefix.Length) -replace '/', '\' } else { Split-Path -Leaf $target }
    $seen[$rel] = $true
    $size = [int64]$f[1]
    $path = if ($setup.IsDir) { Join-Path $target $rel } else { $target }
    if (-not $local.ContainsKey($rel))  { [void]$bad.Add([pscustomobject]@{ Rel = $rel; Path = $path; Why = 'missing' }) }
    elseif ($local[$rel] -ne $size)     { [void]$bad.Add([pscustomobject]@{ Rel = $rel; Path = $path; Why = "wrong size: $($local[$rel]) here, $size on the server" }) }
    elseif ($localHash[$rel] -ne $f[0]) { [void]$bad.Add([pscustomobject]@{ Rel = $rel; Path = $path; Why = "different SHA-256: $($localHash[$rel]) here, $($f[0]) on the server" }) }
    else { $ok++; $okBytes += $size }
  }
  $extra = @($local.Keys | Where-Object { -not $seen.ContainsKey($_) } | Sort-Object)

  Write-Host ("  {0} of {1} files match ({2})." -f $ok, ($ok + $bad.Count), (Format-Size $okBytes))
  if ($extra.Count) {
    Write-Host "  $($extra.Count) file(s) here aren't on the server (left alone):"
    $extra | Select-Object -First 20 | ForEach-Object { Write-Host "    $_" }
  }
  if ($bad.Count) {
    Write-Host "  $($bad.Count) file(s) don't match:"
    $bad | Select-Object -First 50 | ForEach-Object { Write-Host "    $($_.Rel): $($_.Why)" }
    if ($bad.Count -gt 50) { Write-Host "    ... and $($bad.Count - 50) more" }
  }
  , $bad
}

# ---------- start ----------

$outDir = Join-Path $HOME 'paste-out'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$log = Join-Path $outDir "getsetup-$stamp.txt"
Start-Transcript -Path $log | Out-Null
$code = 0
try {
  foreach ($exe in 'ssh.exe', 'sftp.exe') { if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { throw "$exe not found: Windows' OpenSSH Client isn't installed." } }

  Write-Host "Reading the setups on $SshHost..."
  $setup = Select-Setup $query
  if (-not $setup) { Write-Host 'Nothing copied.'; return }
  if ($setup.Name -match '[\\/:*?"<>|]' -or $setup.Name -match '[ .]$') {
    throw "Windows can't hold the name '$($setup.Name)'. Rename it on homelab first."
  }

  # Where it goes.
  if (-not $Destination) { $Destination = Read-Destination (Join-Path $HOME 'Downloads') }
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  $Destination = (Get-Item -LiteralPath $Destination).FullName
  $target = Join-Path $Destination $setup.Name
  Write-Host "Copying $($setup.Path) to: $target"

  # Room for what's still missing.
  $have = [double]((Get-LocalFiles $target $setup.IsDir).Values | Measure-Object -Sum).Sum
  if ($have) { Write-Host "  $(Format-Size $have) of it is already there; the rest resumes." }
  $need = [Math]::Max([double]0, [double]$setup.Size - [double]$have)   # doubles: [Math]::Max(0, ...) picks Int32 and overflows past 2 GB
  $drive = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Destination))
  if ($drive.AvailableFreeSpace -lt $need + 1GB) {
    Write-Host ("  {0} has {1} free; this needs about {2} more." -f $drive.Name, (Format-Size $drive.AvailableFreeSpace), (Format-Size $need))
    if ((Read-Host '  Copy anyway? (y/N)').Trim() -ne 'y') { Write-Host 'Nothing copied.'; return }
  }

  for ($round = 1; ; $round++) {
    Write-Host ''
    Write-Host 'Downloading (Ctrl+C stops it; run getsetup again with the same choices to resume)...'
    $sftpCode = Invoke-Download $setup $Destination
    if ($sftpCode -ne 0) {
      if (-not (Test-Path -LiteralPath $target)) { throw "sftp ended with exit $sftpCode and nothing arrived; see its message above." }
      Write-Host "  sftp ended with exit $sftpCode; checking what arrived."
    }
    $bad = Test-Copy $setup $target
    if ($bad.Count -eq 0 -and $sftpCode -eq 0) {
      Write-Host ''
      Write-Host "OK: $target matches homelab."
      break
    }
    $code = 1
    if ($bad.Count -eq 0) { Write-Host 'Every file matches, but sftp reported an error; see above.'; break }
    if ($round -ge 3) { Write-Host 'Still not right after 3 tries; stopping. See the list above.'; break }
    if ((Read-Host "Delete the $($bad.Count) bad file(s) here and download them again? (Y/n)").Trim() -eq 'n') { break }
    foreach ($b in $bad) { if (Test-Path -LiteralPath $b.Path -PathType Leaf) { Remove-Item -LiteralPath $b.Path -Force } }
    $code = 0
  }
} catch {
  Write-Host "getsetup: $($_.Exception.Message)"
  $code = 1
} finally {
  Stop-Transcript | Out-Null
  Write-Host "Transcript: $log"
  if (-not $query) { $null = Read-Host 'Enter to close' }
}
exit $code
