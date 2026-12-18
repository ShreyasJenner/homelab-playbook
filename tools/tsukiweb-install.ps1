<#
.SYNOPSIS
  Installs the offline Tsukihime (tsukiweb) package on this laptop, for the account that runs it:
  the session script and icon in C:\Tools\tsukiweb, and a wrapped Desktop\Tsukihime.lnk. Shipped as
  install.ps1 in the package (follow-up 117); install.cmd runs it.

.DESCRIPTION
  Extract the package so this script is in C:\Games\tsukiweb-public (another folder works too: the
  shortcut points at wherever the package is). Then run install.cmd, or:
    powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 [-Yes] [-Kiosk]

  -Kiosk adds -Kiosk to the shortcut, so the session opens Firefox in kiosk mode (full screen, no
  title bar, and Esc reaches the game). The Surface uses it, for streaming to the Backbone; the Omen
  doesn't. install.cmd passes no switches, so on the Surface run install.ps1 -Kiosk instead.

  It checks the package, Ludusavi, the "tsukiweb-public" entry in vn-manifest.yaml and Firefox, shows
  what it will do, and asks before changing anything (-Yes skips the question). Then it:
    1. Copies tsukiweb-session.ps1 and icon.ico to C:\Tools\tsukiweb. A different session script already
       there is kept as tsukiweb-session.ps1.bak-<date>.
    2. Moves an existing Desktop\Tsukihime.lnk to ~\ludusavi-retired-shortcuts-<date>\.
    A backup never overwrites an earlier one: if its name is taken, the time is added
    (Tsukihime-<HHmmss>.lnk, tsukiweb-session.ps1.bak-<date>-<HHmmss>).
    3. Creates Desktop\Tsukihime.lnk: ludusavi wrap --no-backup around tsukiweb-session.ps1, which
       serves the game with the package's node.exe, opens it in its own Firefox profile
       (~\tsukiweb-firefox), and backs up after the game's window closes.
  It prints the undo lines at the end.

  The saves aren't in the package. The first launch restores the newest backup from
  C:\GameSaves\ludusavi\tsukiweb-public (synced by Syncthing) into ~\tsukiweb-firefox.
#>
param(
  [switch]$Yes,
  [switch]$Kiosk,
  [string]$Tools    = 'C:\Tools\tsukiweb',
  [string]$Ludusavi = 'C:\Tools\ludusavi\ludusavi.exe',
  [string]$Manifest = 'C:\GameSaves\ludusavi\vn-manifest.yaml'
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$date    = Get-Date -Format yyyyMMdd
$lnk     = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Tsukihime.lnk'
$retired = Join-Path $HOME "ludusavi-retired-shortcuts-$date"
$session = Join-Path $Tools 'tsukiweb-session.ps1'
$icon    = Join-Path $Tools 'icon.ico'
$bad = 0
function Say-Ok([string]$m)   { Write-Host "  ok    $m" }
function Say-Warn([string]$m) { Write-Host "  WARN  $m" -ForegroundColor Yellow }
function Say-Bad([string]$m)  { Write-Host "  FAIL  $m" -ForegroundColor Red; $script:bad++ }

Write-Host "Tsukihime offline package: $here"
if (Test-Path -LiteralPath (Join-Path $here 'VERSION.txt')) { Get-Content -LiteralPath (Join-Path $here 'VERSION.txt') | ForEach-Object { Write-Host "  $_" } }
Write-Host "Checks:"
foreach ($f in 'dist\index.html', 'serve.js', 'node\node.exe', 'tsukiweb-session.ps1', 'icon.ico') {
  if (Test-Path -LiteralPath (Join-Path $here $f)) { Say-Ok $f } else { Say-Bad "$f is missing from the package" }
}
if ($here -ine 'C:\Games\tsukiweb-public') { Say-Warn "not in C:\Games\tsukiweb-public; the shortcut will point here instead" }
if (Test-Path -LiteralPath $Ludusavi) { Say-Ok "Ludusavi: $Ludusavi" } else { Say-Bad "Ludusavi not found at $Ludusavi" }
if ((Test-Path -LiteralPath $Manifest) -and (Select-String -LiteralPath $Manifest -SimpleMatch '<home>/tsukiweb-firefox/' -Quiet)) {
  Say-Ok "vn-manifest.yaml has the tsukiweb-firefox entry"
} else { Say-Warn "$Manifest has no <home>/tsukiweb-firefox/ entry yet: Ludusavi won't find the saves. Wait for Syncthing, or add it." }
$ff = @((Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\firefox.exe'), (Join-Path $env:ProgramFiles 'Mozilla Firefox\firefox.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Mozilla Firefox\firefox.exe')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if ($ff) { Say-Ok "Firefox: $ff" } else { Say-Bad "Firefox not found (Store app or Program Files)" }
if (Get-NetTCPConnection -LocalPort 5173 -State Listen -ErrorAction SilentlyContinue) { Say-Warn "something already listens on port 5173; the session would use it instead of the package" }
$sh = New-Object -ComObject WScript.Shell
if (Test-Path -LiteralPath $lnk) { $o = $sh.CreateShortcut($lnk); Write-Host "  now   Tsukihime.lnk: $($o.TargetPath) $($o.Arguments)" }
if ($bad) { Write-Host "Not installing: $bad check(s) failed."; exit 1 }

if (Test-Path -LiteralPath $Ludusavi) {
  Write-Host "Ludusavi's view of the saves (preview, changes nothing):"
  $ErrorActionPreference = 'Continue'
  & $Ludusavi backup --preview 'tsukiweb-public' 2>&1 | ForEach-Object { "    $_" } | Write-Host
  $ErrorActionPreference = 'Stop'
}

$args1 = 'wrap --name "tsukiweb-public" --force --ask-downgrade --no-backup --gui -- "' +
  "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" +
  '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $session + '" -Title "tsukiweb-public" -GameDir "' + $here + '"'
if ($Kiosk) { $args1 += ' -Kiosk' }
Write-Host "Will:"
Write-Host "  1. copy tsukiweb-session.ps1 and icon.ico to $Tools"
if (Test-Path -LiteralPath $lnk) { Write-Host "  2. move the current Tsukihime.lnk to $retired\" }
Write-Host "  3. create $lnk"
Write-Host "       $Ludusavi $args1"
if (-not $Yes) {
  $a = Read-Host "Go ahead? [y/N]"
  if ($a.Trim() -notmatch '^(y|yes)$') { Write-Host "Nothing changed."; exit 0 }
}

# A backup never overwrites an earlier one: if the dated name is taken, the time is added.
function Get-FreeName([string]$path) {
  if (-not (Test-Path -LiteralPath $path)) { return $path }
  $dir = Split-Path $path; $leaf = Split-Path $path -Leaf; $stamp = Get-Date -Format HHmmss
  $ext = [IO.Path]::GetExtension($leaf)
  if ($ext -eq '.lnk') { Join-Path $dir ([IO.Path]::GetFileNameWithoutExtension($leaf) + "-$stamp$ext") } else { "$path-$stamp" }
}

New-Item -ItemType Directory -Force -Path $Tools | Out-Null
$undo = @()
if ((Test-Path -LiteralPath $session) -and ((Get-FileHash -LiteralPath $session).Hash -ne (Get-FileHash -LiteralPath (Join-Path $here 'tsukiweb-session.ps1')).Hash)) {
  $sbak = Get-FreeName "$session.bak-$date"
  Copy-Item -LiteralPath $session $sbak
  $undo += "Copy-Item '$sbak' '$session' -Force"
  Write-Host "  kept the old session script as $sbak"
}
Copy-Item -LiteralPath (Join-Path $here 'tsukiweb-session.ps1') $session -Force
if (-not (Test-Path -LiteralPath $icon)) { Copy-Item -LiteralPath (Join-Path $here 'icon.ico') $icon }
Write-Host "  copied the session script ($((Get-FileHash -LiteralPath $session).Hash.Substring(0, 12))...) and icon to $Tools"

if (Test-Path -LiteralPath $lnk) {
  New-Item -ItemType Directory -Force -Path $retired | Out-Null
  $old = Get-FreeName (Join-Path $retired 'Tsukihime.lnk')
  Move-Item -LiteralPath $lnk $old
  $undo += "Move-Item '$old' '$lnk' -Force"
  Write-Host "  moved the old shortcut to $old"
} else { $undo += "Remove-Item '$lnk'" }

$s = $sh.CreateShortcut($lnk)
$s.TargetPath = $Ludusavi; $s.Arguments = $args1; $s.WorkingDirectory = $here
$s.IconLocation = "$icon,0"; $s.WindowStyle = 7; $s.Save()
$s = $sh.CreateShortcut($lnk)
Write-Host "  created $lnk"
Write-Host "    $($s.TargetPath) $($s.Arguments)"
Write-Host "Undo:"
[array]::Reverse($undo); $undo | ForEach-Object { Write-Host "  $_" }
Write-Host "Start Tsukihime from the Desktop shortcut. Close the game's Firefox window to end a session; it backs up then."
