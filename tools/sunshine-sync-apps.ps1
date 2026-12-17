<#
.SYNOPSIS
  Keeps Sunshine's app list in step with the wrapped Ludusavi shortcuts on the Desktop.

.DESCRIPTION
  Each Desktop shortcut that runs "ludusavi.exe wrap --name <Title> ... -- <exe>" (the ones addgame.cmd
  makes) becomes a Sunshine app with the same command, named after the shortcut. In VoidLink the game
  then shows next to Desktop: tapping it switches the display first and starts the game inside the
  stream, and when the game quits, Ludusavi backs up and Sunshine ends the stream.
  A shortcut that wraps a script instead of the exe (ludusavi-wait-game.ps1, Tsukihime's session script)
  gets the same command, so the app runs that script too. The app's folder is the shortcut's Start in,
  else the game's exe's folder (after ludusavi-wait-game.ps1) or the script's -GameDir.

  Cover art: a cover.png in the app's folder becomes the app's image-path, the tile VoidLink shows
  (portrait, 600x800 looks right). It must be a real PNG: anything else is reported and left out,
  since Sunshine shows only PNGs. Added, replaced or deleted later, it's picked up as a change on the
  next run. An image-path that doesn't end in cover.png (one set in the web UI, Find Cover's) is
  never touched.

  Dry run by default: it only reports what it would do. Add -Apply to make the changes.
    - New shortcut: asks "Add <name>? [Y/n/never]". "never" puts the title in sunshine-ignore.txt
      next to this script, so later runs skip it. -NoPrompt adds every one that isn't ignored.
    - Changed shortcut (command or folder): the app is updated and keeps its name.
    - App whose shortcut is gone: listed only; -Prune removes it.
    - -Remove <title>: removes only the apps of those Ludusavi titles, once no Desktop shortcut runs
      them, and adds or updates nothing (ludusavi-remove-game.ps1 uses it).
    - Apps that don't run "ludusavi wrap" (Desktop, Steam Big Picture, your own) are never touched.

  The write needs admin, so -Apply asks Windows for it (UAC) for that step alone. It backs up apps.json
  to apps.json.bak-<timestamp>, writes the new list, and restarts SunshineService, unless a stream is
  running, when it asks first. It prints an undo line. Without Sunshine installed it does nothing.

  Never press Quit App in VoidLink while one of these games runs: Sunshine ends the whole process
  tree, so the game closes unsaved and Ludusavi makes no backup. Quit from inside the game.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File C:\Tools\ludusavi\sunshine-sync-apps.ps1          # dry run
  powershell -ExecutionPolicy Bypass -File C:\Tools\ludusavi\sunshine-sync-apps.ps1 -Apply
#>
[CmdletBinding()]
param(
  [switch]$Apply,
  [switch]$NoPrompt,
  [switch]$Prune,
  [string[]]$Remove,
  [string]$SunshineDir = 'C:\Program Files\Sunshine',
  [string]$ApplyPlan   # internal: the elevated step, given the plan file the first step wrote
)

$ErrorActionPreference = 'Stop'
$appsFile = Join-Path $SunshineDir 'config\apps.json'
$logFile  = Join-Path $SunshineDir 'config\sunshine.log'
$wrapRx   = '\bwrap\b.*?--name\s+"([^"]+)".*?\s--\s+"([^"]+)"'

function Get-WrapTitle([string]$cmd) { if ($cmd -match $wrapRx) { $Matches[1] } }

# Cover art: <app folder>\cover.png. The sync owns an app's image-path only while it's empty or
# ends in cover.png, so an image set in the web UI stays.
$coverName = 'cover.png'
function Test-Png([string]$path) {
  $fs = [IO.File]::OpenRead($path)
  try { $b = New-Object byte[] 8; $n = $fs.Read($b, 0, 8) } finally { $fs.Close() }
  ($n -eq 8) -and ([BitConverter]::ToString($b) -eq '89-50-4E-47-0D-0A-1A-0A')
}
function Test-OwnImage($a) {
  $p = "$($a.'image-path')"
  (-not $p) -or ([IO.Path]::GetFileName($p) -eq $coverName)
}
function Set-AppImage($a, [string]$image) {
  if ($image) {
    if ($a.PSObject.Properties['image-path']) { $a.'image-path' = $image } else { $a | Add-Member -NotePropertyName 'image-path' -NotePropertyValue $image }
  } elseif ($a.PSObject.Properties['image-path']) {
    $a.PSObject.Properties.Remove('image-path')
  }
}

# What a wrapped shortcut runs, from its Arguments and Start in folder. Three forms, all
# "wrap --name "<Title>" ... -- <command>":
#   plain:        -- "<exe>"                                                          (addgame's)
#   wait script:  -- "...\powershell.exe" ... -File "...\ludusavi-wait-game.ps1" "<exe>" -Title ...  (RimWorld)
#   own script:   -- "...\powershell.exe" ... -File "<script>.ps1" ... -GameDir "<dir>"            (Tsukihime; no exe)
# Returns Title, Exe (the game's, or $null for its own script) and Dir (the exe's folder, else -GameDir,
# else Start in), or $null when the arguments aren't a wrap. The same function is in all three scripts.
function Get-WrapInfo([string]$Arguments, [string]$WorkDir) {
  if ($Arguments -notmatch $wrapRx) { return $null }
  $title = $Matches[1]; $exe = $Matches[2]; $dir = $null
  if ([IO.Path]::GetFileName($exe) -match '^(powershell|pwsh)\.exe$') {
    if ($Arguments -match '\\ludusavi-wait-game\.ps1"?\s+(?:"([^"]+)"|([^\s"-]\S*))') { $exe = "$($Matches[1])$($Matches[2])" }
    else {
      $exe = $null
      if ($Arguments -match '-GameDir\s+(?:"([^"]+)"|(\S+))') { $dir = "$($Matches[1])$($Matches[2])" } elseif ($WorkDir) { $dir = $WorkDir }
    }
  }
  if ($exe) { $dir = Split-Path $exe }
  [pscustomobject]@{ Title = $title; Exe = $exe; Dir = $dir }
}

function Read-Apps {
  $j = [IO.File]::ReadAllText($appsFile) | ConvertFrom-Json
  if (-not $j.apps) { $j | Add-Member -NotePropertyName apps -NotePropertyValue @() -Force }
  $j
}

function Write-Apps($j) {
  $text = $j | ConvertTo-Json -Depth 10
  $null = $text | ConvertFrom-Json   # refuse to write anything that doesn't parse back
  [IO.File]::WriteAllText($appsFile, $text, (New-Object System.Text.UTF8Encoding $false))
}

# ---------- the elevated step ----------
if ($ApplyPlan) {
  $resultFile = "$ApplyPlan.result.txt"
  $out = New-Object System.Collections.Generic.List[string]
  try {
    $plan  = [IO.File]::ReadAllText($ApplyPlan) | ConvertFrom-Json
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $bak   = "$appsFile.bak-$stamp"
    Copy-Item $appsFile $bak
    $out.Add("backup: $bak")
    $j = Read-Apps   # read again: the file may have changed since the dry run
    $apps = New-Object System.Collections.ArrayList
    foreach ($a in @($j.apps)) {
      $t = Get-WrapTitle $a.cmd
      if ($t -and @($plan.remove) -contains $t) { $out.Add("removed: $($a.name)"); continue }
      $u = @($plan.update) | Where-Object { $_.title -eq $t } | Select-Object -First 1
      if ($t -and $u) {
        $a.cmd = $u.cmd
        if ($a.PSObject.Properties['working-dir']) { $a.'working-dir' = $u.dir } else { $a | Add-Member -NotePropertyName 'working-dir' -NotePropertyValue $u.dir }
        if (Test-OwnImage $a) { Set-AppImage $a $u.image }
        $out.Add("updated: $($a.name)")
      }
      [void]$apps.Add($a)
    }
    foreach ($n in @($plan.add)) {
      if (@($apps | ForEach-Object { Get-WrapTitle $_.cmd }) -contains $n.title) { $out.Add("already there: $($n.name)"); continue }
      $new = [pscustomobject][ordered]@{
        'name' = $n.name; 'cmd' = $n.cmd; 'working-dir' = $n.dir
        'elevated' = $false; 'auto-detach' = $true; 'wait-all' = $true; 'exit-timeout' = 5
      }
      Set-AppImage $new $n.image
      [void]$apps.Add($new)
      $out.Add("added: $($n.name)")
    }
    $j.apps = $apps.ToArray()
    Write-Apps $j
    if ($plan.restart) {
      Restart-Service SunshineService
      $out.Add("SunshineService: $((Get-Service SunshineService).Status); the app list is back in about 30 s")
    } else {
      $out.Add('SunshineService not restarted (a stream was running): restart it later, or the new list stays unseen')
    }
    $out.Add("undo (elevated): Copy-Item '$bak' '$appsFile' -Force; Restart-Service SunshineService")
  } catch {
    $out.Add("FAILED: $($_.Exception.Message)")
  }
  [IO.File]::WriteAllLines($resultFile, $out)
  exit
}

# ---------- the dry run, and the questions ----------
if (-not (Test-Path $appsFile)) { "Sunshine isn't installed here ($appsFile not found): nothing to do."; return }

$ignoreFile = Join-Path $PSScriptRoot 'sunshine-ignore.txt'
$ignored = @()
if (Test-Path $ignoreFile) { $ignored = @(Get-Content $ignoreFile | Where-Object { $_ -match '\S' } | ForEach-Object { $_.Trim() }) }

$shell = New-Object -ComObject WScript.Shell
$desktop = [Environment]::GetFolderPath('Desktop')
$wanted = @{}
$badCovers = @()
foreach ($lnk in Get-ChildItem $desktop -Filter *.lnk) {
  $s = $shell.CreateShortcut($lnk.FullName)
  if ($s.TargetPath -notmatch '\\ludusavi\.exe$') { continue }
  $w = Get-WrapInfo $s.Arguments $s.WorkingDirectory
  if (-not $w) { continue }
  $title = $w.Title
  $dir = if ($s.WorkingDirectory) { $s.WorkingDirectory } else { $w.Dir }
  $image = $null
  if ($dir) {
    $cover = Join-Path $dir $coverName
    if (Test-Path -LiteralPath $cover -PathType Leaf) {
      if (Test-Png $cover) { $image = $cover } else { $badCovers += $cover }
    }
  }
  $wanted[$title] = [pscustomobject]@{ name = $lnk.BaseName; title = $title; cmd = "`"$($s.TargetPath)`" $($s.Arguments)"; dir = $dir; image = $image }
}

$j = Read-Apps
$have = @{}
foreach ($a in @($j.apps)) { $t = Get-WrapTitle $a.cmd; if ($t) { $have[$t] = $a } }
$names = @($j.apps | ForEach-Object { $_.name })

$add = @(); $update = @(); $drop = @()   # not $remove: PowerShell names ignore case, and that would clear -Remove
"Sunshine apps from wrapped Desktop shortcuts ($desktop):"
if (-not $Remove) { foreach ($c in $badCovers) { "  warning $c isn't a PNG file, so it's left out (Sunshine shows only PNGs)" } }
foreach ($w in $wanted.Values | Sort-Object name) {
  if ($Remove) { continue }   # -Remove adds and updates nothing
  $a = $have[$w.title]
  if ($a) {
    $why = @()
    if ($a.cmd -ne $w.cmd -or $a.'working-dir' -ne $w.dir) { $why += 'its shortcut changed' }
    if ((Test-OwnImage $a) -and "$($a.'image-path')" -ne "$($w.image)") { $why += $(if ($w.image) { "cover: $($w.image)" } else { 'cover.png gone: no cover' }) }
    if ($why) { "  update  $($a.name)  ($($why -join '; '))"; $update += $w }
    else { "  ok      $($a.name)" }
    continue
  }
  if ($ignored -contains $w.title) { "  ignored $($w.name)  (in sunshine-ignore.txt)"; continue }
  if ($names -contains $w.name) { "  skip    $($w.name)  (an app with that name already exists and doesn't run this shortcut)"; continue }
  if (-not $Apply -or $NoPrompt) { "  new     $($w.name)$(if ($w.image) { "  (cover: $($w.image))" })"; $add += $w; continue }
  $ans = Read-Host "  new     $($w.name): add it? [Y/n/never]"
  switch -Regex ($ans.Trim()) {
    '^(never|nev)$' { Add-Content -Path $ignoreFile -Value $w.title; "          ignored from now on ($ignoreFile)" }
    '^(n|no)$'      { "          skipped this time" }
    default         { $add += $w }
  }
}
foreach ($t in $have.Keys) {
  if ($wanted.ContainsKey($t)) {
    if ($Remove -contains $t) { "  kept    $($have[$t].name)  (a Desktop shortcut still runs it)" }
    continue
  }
  if ($Prune -or ($Remove -contains $t)) { "  remove  $($have[$t].name)  (no shortcut runs it)"; $drop += $t }
  elseif (-not $Remove) { "  orphan  $($have[$t].name)  (no shortcut runs it; -Prune removes it)" }
}

if (-not ($add.Count + $update.Count + $drop.Count)) { "Nothing to change."; return }
if (-not $Apply) { "Dry run: run again with -Apply to make these changes."; return }

# a stream is running if the current log's last CLIENT CONNECTED comes after its last CLIENT DISCONNECTED
$restart = $true
$conn = @(Select-String -Path $logFile -Pattern 'CLIENT (DIS)?CONNECTED' -ErrorAction SilentlyContinue)
if ($conn.Count -and $conn[-1].Line -notmatch 'DISCONNECTED') {
  $ans = Read-Host "A stream seems to be running, and restarting Sunshine drops it. Restart anyway? [y/N]"
  $restart = $ans.Trim() -match '^(y|yes)$'
}

$plan = [pscustomobject]@{ add = $add; update = $update; remove = $drop; restart = $restart }
$planFile = Join-Path $env:TEMP ("sunshine-apps-plan-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
[IO.File]::WriteAllText($planFile, ($plan | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding $false))

"Writing apps.json needs admin: Windows will ask."
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($isAdmin) {
  & $PSCommandPath -ApplyPlan $planFile -SunshineDir $SunshineDir
} else {
  try {
    Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-ApplyPlan', "`"$planFile`"", '-SunshineDir', "`"$SunshineDir`"")
  } catch { "Not changed: admin was refused ($($_.Exception.Message))."; return }
}
if (Test-Path "$planFile.result.txt") { Get-Content "$planFile.result.txt" | ForEach-Object { "  $_" } } else { "No result file: the elevated step didn't run." }
