<#
.SYNOPSIS
  Keeps Sunshine's app list in step with the wrapped Ludusavi shortcuts on the Desktop.

.DESCRIPTION
  Each Desktop shortcut that runs "ludusavi.exe wrap --name <Title> ... -- <exe>" (the ones addgame.cmd
  makes) becomes a Sunshine app with the same command, named after the shortcut. In VoidLink the game
  then shows next to Desktop: tapping it switches the display first and starts the game inside the
  stream, and when the game quits, Ludusavi backs up and Sunshine ends the stream.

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
        $out.Add("updated: $($a.name)")
      }
      [void]$apps.Add($a)
    }
    foreach ($n in @($plan.add)) {
      if (@($apps | ForEach-Object { Get-WrapTitle $_.cmd }) -contains $n.title) { $out.Add("already there: $($n.name)"); continue }
      [void]$apps.Add([pscustomobject][ordered]@{
        'name' = $n.name; 'cmd' = $n.cmd; 'working-dir' = $n.dir
        'elevated' = $false; 'auto-detach' = $true; 'wait-all' = $true; 'exit-timeout' = 5
      })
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
foreach ($lnk in Get-ChildItem $desktop -Filter *.lnk) {
  $s = $shell.CreateShortcut($lnk.FullName)
  if ($s.TargetPath -notmatch '\\ludusavi\.exe$') { continue }
  if ($s.Arguments -notmatch $wrapRx) { continue }
  $title = $Matches[1]; $exe = $Matches[2]
  $dir = if ($s.WorkingDirectory) { $s.WorkingDirectory } else { Split-Path $exe }
  $wanted[$title] = [pscustomobject]@{ name = $lnk.BaseName; title = $title; cmd = "`"$($s.TargetPath)`" $($s.Arguments)"; dir = $dir }
}

$j = Read-Apps
$have = @{}
foreach ($a in @($j.apps)) { $t = Get-WrapTitle $a.cmd; if ($t) { $have[$t] = $a } }
$names = @($j.apps | ForEach-Object { $_.name })

$add = @(); $update = @(); $drop = @()   # not $remove: PowerShell names ignore case, and that would clear -Remove
"Sunshine apps from wrapped Desktop shortcuts ($desktop):"
foreach ($w in $wanted.Values | Sort-Object name) {
  if ($Remove) { continue }   # -Remove adds and updates nothing
  $a = $have[$w.title]
  if ($a) {
    if ($a.cmd -ne $w.cmd -or $a.'working-dir' -ne $w.dir) { "  update  $($a.name)  (its shortcut changed)"; $update += $w }
    else { "  ok      $($a.name)" }
    continue
  }
  if ($ignored -contains $w.title) { "  ignored $($w.name)  (in sunshine-ignore.txt)"; continue }
  if ($names -contains $w.name) { "  skip    $($w.name)  (an app with that name already exists and doesn't run this shortcut)"; continue }
  if (-not $Apply -or $NoPrompt) { "  new     $($w.name)"; $add += $w; continue }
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
