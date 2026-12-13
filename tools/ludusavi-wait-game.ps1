<#
.SYNOPSIS
  Starts a game and waits until no copy of its exe has been running for -GraceSeconds. With -Title,
  then backs the game up with Ludusavi. Run it under "ludusavi wrap" in place of the game's exe.

.DESCRIPTION
  Two problems with a plain "ludusavi wrap -- <exe>", both seen with RimWorld on 2026-12-02:

  1. Wrap backs up when the process it started exits. A game that restarts itself starts a new copy
     of its exe and then exits (RimWorld after a mod change or its Restart button). Wrap backs up at
     the restart and finishes, so nothing backs up the session after it. The next wrapped launch finds
     live saves newer than the newest backup and asks whether to restore, and Yes overwrites them.
     So this script waits for every copy of the exe, checking every 2 s for a process with that exact
     path, and returns only once none has been seen for -GraceSeconds in a row.

  2. In an account with a Ludusavi redirect (C:/Users/<second> <-> C:/Users/alice), the backup-side
     --ask-downgrade check of v0.31.0 reads file times at the redirected path (alice's), which the
     second account can't read. Every file then counts as older, so after every session that changed
     anything it asks "The existing backup is newer than the current data", and No skips the backup.
     So the shortcut wraps with --no-backup (keeping the restore-side check, which reads the live
     files and works), and this script backs up itself with "ludusavi backup --force <Title>", which
     has no downgrade question. That question only matters for a game played on both laptops.

  Shortcut arguments (target C:\Tools\ludusavi\ludusavi.exe, Start in the game folder):
    wrap --name "<Title>" --force --ask-downgrade --no-backup --gui -- "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
      -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\ludusavi\ludusavi-wait-game.ps1" "<exe>" -Title "<Title>"

  One session per game at a time: the script holds a mutex named after the exe while it runs. A second
  launch (the shortcut clicked twice) logs that and exits at once, with no second game and no backup.
  Without it, both scripts wait for the same exe and back up within a second of each other at the end,
  which for Tsukihime left mapping.yaml unsynced (2026-12-12 incident, follow-up 118).

  Each run appends to ~\ludusavi-wait-game.log: start, end and the backup's result.

  The other tools take the first quoted path after "--" as the game's exe, so they see PowerShell:
  sunshine-sync-apps.ps1 would add a Sunshine app that runs this script, and ludusavi-setup-games.ps1
  and ludusavi-remove-game.ps1 don't recognize the shortcut as the game's (removegame falls back to
  ludusavi find for the title).

.EXAMPLE
  ludusavi-wait-game.ps1 "C:\Games\RimWorld\RimWorldWin64.exe" -Title "RimWorld"
#>
param(
  [Parameter(Mandatory = $true, Position = 0)][string]$Exe,
  [string]$Title,
  [int]$GraceSeconds = 15,
  [string]$Ludusavi = 'C:\Tools\ludusavi\ludusavi.exe'
)
$ErrorActionPreference = 'Stop'
$log = Join-Path $HOME 'ludusavi-wait-game.log'
function Write-Log([string]$m) { Add-Content -LiteralPath $log -Value ('{0}  {1}' -f (Get-Date).ToString('s'), $m) }

$Exe  = [IO.Path]::GetFullPath($Exe)
$name = [IO.Path]::GetFileNameWithoutExtension($Exe)
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { Write-Log "not found: $Exe"; throw "Not found: $Exe" }

function Get-GameCount {
  @(Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.Path -and ($_.Path -ieq $Exe) }).Count
}

# Held until this process exits; Windows releases it then even if the script is killed.
$mutex = New-Object System.Threading.Mutex($false, ('Local\ludusavi-wait-game ' + $Exe.ToLowerInvariant().Replace('\', '/')))
$owner = $false
try { $owner = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owner = $true }
if (-not $owner) {
  Write-Log "another session of $name.exe is already running: this launch does nothing (no game, no backup)"
  exit 0
}

Write-Log "start $Exe"
Start-Process -FilePath $Exe -WorkingDirectory (Split-Path -LiteralPath $Exe)

$idle = 0
while ($idle -lt $GraceSeconds) {
  Start-Sleep -Seconds 2
  if ((Get-GameCount) -gt 0) { $idle = 0 } else { $idle += 2 }
}
Write-Log "no $name.exe for $GraceSeconds s"

if ($Title) {
  $ErrorActionPreference = 'Continue'   # 5.1 turns a native command's stderr into errors; keep it as text
  $out =& $Ludusavi backup --force $Title 2>&1 | Out-String
  $code = $LASTEXITCODE
  Write-Log ("backup `"$Title`" exit $code" + $(if ($code -ne 0) { ": " + ($out -replace '\s+', ' ').Trim() } else { '' }))
  exit $code
}
