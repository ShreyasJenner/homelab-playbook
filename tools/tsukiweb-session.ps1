<#
.SYNOPSIS
  Runs one Tsukihime (tsukiweb) session: starts the game server, opens the game in its own Firefox
  profile, waits until that Firefox has closed, stops the server and, with -Title, backs up with Ludusavi.
  Run it under "ludusavi wrap --no-backup" from Desktop\Tsukihime.lnk.

.DESCRIPTION
  Tsukiweb is a web app in C:\Games\tsukiweb-public, served on port 5173. Its saves are in Firefox's
  localStorage for http://localhost:5173, so they live in a Firefox profile.

  The server: when the game folder holds the offline package's serve.js and node\node.exe (follow-up
  117), it runs "node\node.exe serve.js 5173", which serves the built game in dist\ with no internet and
  no Node install. Otherwise (the source project) it runs "npm start -- --port 5173 --strictPort".

  Firefox: the Store app's alias in %LOCALAPPDATA%\Microsoft\WindowsApps, else a normal install under
  Program Files. -Firefox overrides both.

  -Kiosk (the Surface only, 2026-12-18): opens the game's Firefox with --kiosk, full screen with no
  title bar, tabs or menus, which F11 can't leave. The game's own full screen is the browser's
  Fullscreen API, which Firefox always leaves on Esc, so the Backbone's Esc (tsukiweb's menu) left full
  screen instead of reaching the game. In kiosk the window itself is full screen and Esc reaches the
  page; leave the game's own full-screen setting off. Close the window with Alt+F4.

  Why a profile of its own (follow-up 91, 2026-12-12): Firefox is also used for everyday browsing. In
  the everyday profile, a wrapped launch would restore into storage that the open browser holds, and the
  backup could only run once every Firefox window had closed. The game's profile, -ProfileDir, is used
  by nothing else: Firefox runs it as a second instance beside the everyday one, the restore before a
  session writes into a profile nobody has open, and the session ends when that instance's window closes.
  Its folder name is the same on every laptop, so vn-manifest.yaml can name it with <home>.

  The session's Firefox is found by its command line, which contains -ProfileDir. (Some firefox.exe
  processes have no readable path, so matching on the exe path as ludusavi-wait-game.ps1 does won't
  work here.) The script waits until none has been seen for -GraceSeconds in a row, which also covers
  Firefox restarting itself.

  One session at a time: the script holds the mutex Local\tsukiweb-session while it runs. A second launch
  (the shortcut clicked twice, seen on the Omen on 2026-12-12) logs that and exits at once, with no
  second tab, server or backup: two tabs of the game could overwrite each other's saves, and two
  backups at once could collide. If the game's Firefox is open without a session holding the mutex,
  it only opens the game URL in it and exits. If the server already answers, it is used and left running.

  Shortcut arguments (target C:\Tools\ludusavi\ludusavi.exe, Start in C:\Games\tsukiweb-public):
    wrap --name "tsukiweb-public" --force --ask-downgrade --no-backup --gui -- "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
      -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\tsukiweb\tsukiweb-session.ps1" -Title "tsukiweb-public"
      -GameDir "C:\Games\tsukiweb-public" [-Kiosk]

  Each run appends to ~\tsukiweb-session.log.

.EXAMPLE
  tsukiweb-session.ps1 -Title "tsukiweb-public"
#>
param(
  [string]$Title,
  [string]$GameDir    = 'C:\Games\tsukiweb-public',
  [string]$ProfileDir = (Join-Path $HOME 'tsukiweb-firefox'),
  [string]$Url        = 'http://localhost:5173',
  [string]$Firefox,
  [int]$GraceSeconds  = 15,
  [string]$Ludusavi   = 'C:\Tools\ludusavi\ludusavi.exe',
  [switch]$Kiosk
)
$ErrorActionPreference = 'Stop'
$log = Join-Path $HOME 'tsukiweb-session.log'
function Write-Log([string]$m) { Add-Content -LiteralPath $log -Value ('{0}  {1}' -f (Get-Date).ToString('s'), $m) }

function Get-GameFirefoxCount {
  @(Get-CimInstance Win32_Process -Filter "Name = 'firefox.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($ProfileDir, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count
}
function Test-Server {
  try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 $Url | Out-Null; $true } catch { $false }
}
function Open-Game {
  $a = @('-profile', "`"$ProfileDir`"", $Url)
  if ($Kiosk) { $a = @('--kiosk') + $a }
  Start-Process -FilePath $Firefox -ArgumentList $a
}

if (-not $Firefox) {
  $Firefox = @(
    (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\firefox.exe'),
    (Join-Path $env:ProgramFiles 'Mozilla Firefox\firefox.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Mozilla Firefox\firefox.exe')
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
Write-Log "start (profile $ProfileDir, firefox $Firefox$(if ($Kiosk) { ', kiosk' }))"
if (-not $Firefox) { Write-Log "Firefox not found: no session"; exit 1 }

# Held until this process exits; Windows releases it then even if the script is killed.
$mutex = New-Object System.Threading.Mutex($false, 'Local\tsukiweb-session')
$owner = $false
try { $owner = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owner = $true }
if (-not $owner) {
  Write-Log "another session is already running: this launch does nothing (no tab, no server, no backup)"
  exit 0
}
if (-not (Test-Path -LiteralPath $ProfileDir)) { New-Item -ItemType Directory -Path $ProfileDir | Out-Null; Write-Log "created $ProfileDir" }

if ((Get-GameFirefoxCount) -gt 0) {
  Write-Log "the game's Firefox is already open: opened $Url in it, no backup from this run"
  Open-Game
  exit 0
}

$server = $null
if (Test-Server) {
  Write-Log "server already answering at ${Url}: using it, and leaving it running"
} else {
  $serveJs = Join-Path $GameDir 'serve.js'; $nodeExe = Join-Path $GameDir 'node\node.exe'
  if ((Test-Path -LiteralPath $serveJs) -and (Test-Path -LiteralPath $nodeExe)) {
    $server = Start-Process -FilePath $nodeExe -WorkingDirectory $GameDir -WindowStyle Minimized -PassThru `
      -ArgumentList "`"$serveJs`"", '5173'
    Write-Log "server: offline package (serve.js)"
  } else {
    $server = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -WorkingDirectory $GameDir -WindowStyle Minimized -PassThru `
      -ArgumentList '/c title Tsukihime server - stops when the game window closes & npm start -- --port 5173 --strictPort'
    Write-Log "server: npm start (source project)"
  }
  $up = $false
  for ($i = 0; $i -lt 60 -and -not $up; $i++) { Start-Sleep -Seconds 1; $up = Test-Server }
  if (-not $up) {
    Write-Log "server didn't answer within 60 s: stopped it, no Firefox, no backup"
    & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $server.Id 2>&1 | Out-Null
    exit 1
  }
  Write-Log "server up (pid $($server.Id))"
}

Open-Game

# Wait for the game's Firefox to appear (up to 60 s), then until it has been gone for -GraceSeconds.
$seen = $false
for ($i = 0; $i -lt 30 -and -not $seen; $i++) { Start-Sleep -Seconds 2; $seen = (Get-GameFirefoxCount) -gt 0 }
if ($seen) {
  $idle = 0
  while ($idle -lt $GraceSeconds) {
    Start-Sleep -Seconds 2
    if ((Get-GameFirefoxCount) -gt 0) { $idle = 0 } else { $idle += 2 }
  }
  Write-Log "the game's Firefox gone for $GraceSeconds s"
} else {
  Write-Log "the game's Firefox never appeared within 60 s"
}

if ($server) {
  & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $server.Id 2>&1 | Out-Null
  Write-Log "server stopped"
}

if (-not $seen) { exit 1 }
if ($Title) {
  $ErrorActionPreference = 'Continue'   # 5.1 turns a native command's stderr into errors; keep it as text
  $out = & $Ludusavi backup --force $Title 2>&1 | Out-String
  $code = $LASTEXITCODE
  Write-Log ("backup `"$Title`" exit $code" + $(if ($code -ne 0) { ": " + ($out -replace '\s+', ' ').Trim() } else { '' }))
  exit $code
}
