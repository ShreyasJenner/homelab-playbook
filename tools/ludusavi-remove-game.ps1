<#
.SYNOPSIS
  Removes one game from this laptop and keeps its saves: the counterpart of ludusavi-setup-games.ps1.

.DESCRIPTION
  The easy way in is removegame.cmd, next to this file: drag the game's folder onto it, or double-click
  it and drag the folder or the game's Desktop shortcut into the window, or run
  "removegame <folder, shortcut or name>". It runs this script with -Apply for that one game.

  Dry run by default: it only reports what it would do. Add -Apply to make the changes. One game per run.

  It removes only what is on this laptop: the game folder in C:\Games, the shortcuts to it, its Sunshine
  app and its Apps & features entry. It never touches C:\GameSaves\ludusavi (the backups, which sync to
  homelab and the other laptop) or vn-manifest.yaml. So putting the game back in C:\Games\<the same
  name> and running addgame brings the saves back: the first wrapped launch restores the newest backup.

  The steps:
    1. Works out the game folder (only ever a folder directly in C:\Games) from what you gave it, and the
       Ludusavi title from the game's wrapped shortcut, else from Ludusavi's find. A wrapped shortcut that
       runs ludusavi-wait-game.ps1 counts as the game's by the exe after the script; one that runs the
       game's own script (Tsukihime's) by its -GameDir, else its Start in folder.
    2. Stops if the game is running.
    3. Saves: previews a Ludusavi backup. If the live saves differ from the newest backup:
         - and a live save file is newer than that backup: makes a backup (with -Apply), then checks that
           Ludusavi reports the live saves as Same as the newest backup;
         - and none is newer (the newest backup is likely the other laptop's): stops, because a backup now
           would make this laptop's older saves the newest. Start the game once from its wrapped
           shortcut (it restores the newest backup), quit, and run this again.
       It also stops if a save-like folder inside the game folder (savedata, saves, ...) holds files that
       Ludusavi doesn't back up, since deleting the folder would lose them.
    4. With -Apply, asks Syncthing (if it answers on 127.0.0.1:8384) to rescan and waits up to a minute for
       homelab to have everything. This step can't put the saves at risk: the backup stays in
       C:\GameSaves\ludusavi on this laptop and syncs later if it times out.
    5. With -Apply, after you type "delete":
         - moves every shortcut to the game (the wrapped one too) to ~\removegame-retired-shortcuts-<date>\
           (one on the Public Desktop or in the all-users Start menu needs admin: Windows asks);
         - removes its Sunshine app with sunshine-sync-apps.ps1 -Remove, when both are here;
         - exports its Apps & features entry to ~\removegame-uninstall-<timestamp>-<n>.reg, then deletes the
           entry (one in HKLM needs admin). Its uninstaller isn't run: after addgame's move it may still
           point at the old paths, and the folder is deleted anyway;
         - deletes the game folder for good, with rmdir (which doesn't follow junctions). This can't be
           undone: keep the installer or archive if you'll want the game again.
  It writes a transcript to ~\paste-out\removegame-<timestamp>.txt and prints undo lines for every step but the
  folder. Start menu folders an installer made are left behind, empty.

.EXAMPLE
  removegame "Hentai Prison"
  powershell -ExecutionPolicy Bypass -File .\ludusavi-remove-game.ps1 "Hentai Prison"          # dry run
  powershell -ExecutionPolicy Bypass -File .\ludusavi-remove-game.ps1 -Apply "$HOME\Desktop\Hentai Prison.lnk"
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
  [string[]]$Game,
  [switch]$Apply,
  [string]$GamesRoot       = 'C:\Games',
  [string]$Ludusavi        = 'C:\Tools\ludusavi\ludusavi.exe',
  [string]$BackupRoot      = 'C:\GameSaves\ludusavi',
  [string]$SunshineDir     = 'C:\Program Files\Sunshine',
  [string]$SyncthingGui    = 'http://127.0.0.1:8384',
  [string]$SyncthingHome   = '',
  [string]$SyncthingFolder = 'ludusavi'
)

Add-Type -AssemblyName System.Web.Extensions
$json = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$json.MaxJsonLength = [int]::MaxValue   # case-sensitive keys, unlike ConvertFrom-Json in PS 5.1

$stamp     = Get-Date -Format 'yyyyMMdd-HHmmss'
$retireDir = Join-Path $HOME ("removegame-retired-shortcuts-" + (Get-Date -Format 'yyyyMMdd'))
$GamesRoot = [IO.Path]::GetFullPath($GamesRoot).TrimEnd('\')
$wrapRx    = '\bwrap\b.*?--name\s+"([^"]+)".*?\s--\s+"([^"]+)"'   # the same as sunshine-sync-apps.ps1's
$undo      = New-Object System.Collections.Generic.List[string]

# ---------- helpers (the Ludusavi and shortcut ones as in ludusavi-setup-games.ps1) ----------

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

function ConvertTo-Arg([string]$a) {
  # Windows argv quoting: double backslashes before a quote, escape the quote, wrap in quotes.
  $a = $a -replace '(\\*)"', '$1$1\"'
  $a = $a -replace '(\\+)$', '$1$1'
  '"' + $a + '"'
}

function Invoke-Ludusavi([string[]]$ArgList) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $Ludusavi
  $psi.Arguments = ($ArgList | ForEach-Object { ConvertTo-Arg $_ }) -join ' '
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
  $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
  $psi.CreateNoWindow = $true
  # Ignore a "Run this program as an administrator" compatibility flag on ludusavi.exe.
  $psi.EnvironmentVariables['__COMPAT_LAYER'] = 'RunAsInvoker'
  $p = [Diagnostics.Process]::Start($psi)
  $errTask = $p.StandardError.ReadToEndAsync()
  $out = $p.StandardOutput.ReadToEnd()
  $p.WaitForExit()
  [pscustomobject]@{ Out = $out; Err = $errTask.Result; Code = $p.ExitCode }
}

# Runs "<sub> --api <rest>" and returns the parsed JSON (a Dictionary), or $null.
function Invoke-LudusaviApi([string]$Sub, [string[]]$Rest) {
  $r = Invoke-Ludusavi (@($Sub, '--api') + $Rest)
  if (-not $r.Out.Trim()) { return $null }
  try { return $json.DeserializeObject($r.Out) } catch { return $null }
}

function Get-Games($data) {
  if ($data -and $data.ContainsKey('games') -and $data['games'] -is [System.Collections.IDictionary]) { return $data['games'] }
  return @{}
}

function Select-Option([string]$Question, [string[]]$Options) {
  Write-Host "  $Question"
  for ($i = 0; $i -lt $Options.Count; $i++) { Write-Host ("    [{0}] {1}" -f ($i + 1), $Options[$i]) }
  Write-Host '    [s] none of these'
  while ($true) {
    $a = Read-Host '  Choose'
    if ($a -eq 's') { return $null }
    $n = 0
    if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $Options.Count) { return $Options[$n - 1] }
  }
}

# Runs one PowerShell command elevated (Windows shows a UAC prompt). Returns $false if declined.
function Invoke-Elevated([string]$Command) {
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
  try {
    Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -EncodedCommand $enc" -ErrorAction Stop
    return $true
  } catch { return $false }
}

function ConvertTo-PsLiteral([string]$s) { "'" + ($s -replace "'", "''") + "'" }

function Test-Under([string]$Path, [string]$Dir) {
  if (-not $Path -or -not $Dir) { return $false }
  $Path.StartsWith($Dir.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-AllShortcuts {
  $sh = New-Object -ComObject WScript.Shell
  $dirs = @(
    [Environment]::GetFolderPath('Desktop'),
    [Environment]::GetFolderPath('CommonDesktopDirectory'),
    [Environment]::GetFolderPath('Programs'),
    [Environment]::GetFolderPath('CommonPrograms'),
    (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
  foreach ($d in $dirs) {
    Get-ChildItem -LiteralPath $d -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
      try {
        $s = $sh.CreateShortcut($_.FullName)
        [pscustomobject]@{ Path = $_.FullName; Target = $s.TargetPath; Args = $s.Arguments; WorkDir = $s.WorkingDirectory }
      } catch { }
    }
  }
}

# Save-like folders inside the game folder, as full paths (the same names addgame offers).
function Get-SaveDirs([string]$GameDir) {
  @(Get-ChildItem -LiteralPath $GameDir -Directory -Recurse -Depth 2 -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^(save|saves|savedata(_\w+)?|save_data|savegames?|userdata|mysav)$' } |
    ForEach-Object { $_.FullName })
}

# Ludusavi's API paths (C:/Games/X/savedata/f, maybe with \\?\) -> C:\Games\X\savedata\f
function ConvertTo-WinPath([string]$p) { (($p -replace '^(\\\\|//)\?(\\|/)', '') -replace '/', '\').TrimEnd('\') }

function Get-SaveState([string]$Title) {
  $pv = Get-Games (Invoke-LudusaviApi 'backup' @('--preview', $Title))
  $files = New-Object System.Collections.Generic.List[string]
  $change = ''; $reg = 0
  if ($pv.ContainsKey($Title)) {
    $e = $pv[$Title]; $change = $e['change']
    if ($e['files'] -is [System.Collections.IDictionary]) {
      foreach ($k in $e['files'].Keys) { if (-not $e['files'][$k]['ignored']) { $files.Add((ConvertTo-WinPath $k)) } }
    }
    if ($e['registry'] -is [System.Collections.IDictionary]) { $reg = $e['registry'].Count }
  }
  [pscustomobject]@{ Files = $files.ToArray(); Change = $change; Reg = $reg }
}

# Ludusavi's "when" (RFC 3339, up to 9 fractional digits; .NET takes 7) as UTC.
function ConvertTo-UtcTime([string]$s) { ([datetime]($s -replace '(\.\d{7})\d+', '$1')).ToUniversalTime() }

function Get-Backups([string]$Title) {
  $bk = Get-Games (Invoke-LudusaviApi 'backups' @($Title))
  if ($bk.ContainsKey($Title) -and $bk[$Title]['backups']) { return @($bk[$Title]['backups'] | Sort-Object { ConvertTo-UtcTime $_['when'] }) }
  @()
}

# Files in save-like folders inside the game folder that Ludusavi's backup doesn't include.
function Get-UncoveredSaves([string]$GameDir, [string[]]$Covered) {
  $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
  foreach ($c in $Covered) { [void]$set.Add($c) }
  @(Get-SaveDirs $GameDir | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -File -Force -ErrorAction SilentlyContinue } |
    Where-Object { -not $set.Contains($_.FullName) } | ForEach-Object { $_.FullName } | Select-Object -Unique)
}

function Find-Title([string]$Folder) {
  $exact = @((Get-Games (Invoke-LudusaviApi 'find' @($Folder))).Keys)
  if ($exact.Count -eq 1) { return $exact[0] }
  $norm = @((Get-Games (Invoke-LudusaviApi 'find' @('--normalized', $Folder))).Keys)
  if ($norm.Count -eq 1) { return $norm[0] }
  if ($norm.Count -gt 1) { return (Select-Option "Several Ludusavi titles match '$Folder'. Which one is this game?" $norm) }
  $null
}

# Apps & features entries whose install folder, uninstaller or icon is in the game folder.
function Get-UninstallEntries([string]$Dir) {
  $roots = @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
             'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
             'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')
  foreach ($r in $roots) {
    if (-not (Test-Path -LiteralPath $r)) { continue }
    foreach ($k in @(Get-ChildItem -LiteralPath $r -ErrorAction SilentlyContinue)) {
      $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
      if (-not $p) { continue }
      $paths = @($p.InstallLocation, $p.'Inno Setup: App Path')
      foreach ($v in @($p.UninstallString, $p.QuietUninstallString, $p.DisplayIcon)) {
        if ($v) { $paths += @([regex]::Matches([string]$v, '[A-Za-z]:\\[^"]*?\.exe') | ForEach-Object { $_.Value }) }
      }
      $hit = @($paths | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim().Trim('"').TrimEnd('\') } |
               Where-Object { ($_ -ieq $Dir) -or (Test-Under $_ $Dir) })
      if ($hit.Count) {
        [pscustomobject]@{ Key = $k.Name; Name = $p.DisplayName; Machine = ($k.Name -like 'HKEY_LOCAL_MACHINE\*') }
      }
    }
  }
}

# Turns a folder, shortcut, exe or name into the game's folder, C:\Games\<name>.
# Returns @{ Dir; Lnk; Title } (Lnk and Title only when a shortcut was given), or $null.
function Resolve-GameInput([string]$Item) {
  $g = $Item.Trim().Trim('"').Trim().TrimEnd('\')
  if (-not $g) { return $null }
  $lnk = $null; $title = $null; $p = $null
  if (-not [IO.Path]::IsPathRooted($g)) {
    $c = Join-Path $GamesRoot $g
    if (-not (Test-Path -LiteralPath $c -PathType Container)) { Write-Warning "No folder '$g' in $GamesRoot."; return $null }
    $p = $c
  } elseif (-not (Test-Path -LiteralPath $g)) {
    Write-Warning "Not found: $g"; return $null
  } elseif (Test-Path -LiteralPath $g -PathType Container) {
    $p = $g
  } elseif ($g -like '*.lnk') {
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($g)
    $lnk = $g
    if ([IO.Path]::GetFileName($s.TargetPath) -ieq 'ludusavi.exe') {
      $w = Get-WrapInfo $s.Arguments $s.WorkingDirectory
      if (-not $w) { Write-Warning "$g runs Ludusavi, but not as a wrapped game."; return $null }
      $title = $w.Title; $p = if ($w.Exe) { $w.Exe } else { $w.Dir }
    } else { $p = $s.TargetPath }
    if (-not $p) { Write-Warning "$g has no file or folder as its target."; return $null }
  } elseif ([IO.Path]::GetFileName($g) -ieq 'ludusavi.exe') {
    Write-Warning ("That's Ludusavi itself: Windows passed the wrapped shortcut's target, not the shortcut. " +
      "Drag the game folder onto removegame instead, or open removegame and drag the shortcut into its window.")
    return $null
  } else {
    $p = $g   # a file, such as the game's exe
  }

  try { $full = [IO.Path]::GetFullPath($p).TrimEnd('\') } catch { Write-Warning "Not a valid path: $p"; return $null }
  if (-not (Test-Under $full $GamesRoot)) {
    Write-Warning "$full isn't in $GamesRoot. removegame only removes games in $GamesRoot\<name>, where addgame puts them: remove this one by hand."
    return $null
  }
  $dir = Join-Path $GamesRoot ($full.Substring($GamesRoot.Length + 1).Split('\')[0])
  if (-not (Test-Path -LiteralPath $dir -PathType Container)) { Write-Warning "No folder $dir (already removed?)."; return $null }
  @{ Dir = $dir; Lnk = $lnk; Title = $title }
}

# Asks Syncthing to rescan the backups folder and waits until homelab has it all. Best effort:
# it only reports, and never stops the run, because the backup stays on this laptop either way.
function Wait-SyncthingPush {
  $homes = @($SyncthingHome, (Join-Path $env:LOCALAPPDATA 'Syncthing'), 'C:\Users\alice\AppData\Local\Syncthing') | Where-Object { $_ }
  # A second account (ShreyasJenner, guest) can't read alice's profile unless elevated: say so, not "not found".
  $cfg = $null; $denied = $false
  foreach ($d in $homes) {
    $f = Join-Path $d 'config.xml'
    try { if (Test-Path -LiteralPath $f -ErrorAction Stop) { $cfg = $f; break } } catch { $denied = $true }
  }
  $later = "Check that Syncthing (Save sync status, or SyncTrayzor) shows homelab Up to Date before switching laptops."
  if (-not $cfg) {
    if ($denied) { Write-Host "  Syncthing: its config.xml is in another account's profile, which this account can't read without admin (run removegame from an elevated PowerShell to have it checked). $later" }
    else { Write-Host "  Syncthing: no config.xml found to ask it. $later" }
    return
  }
  try {
    $m = @(Select-String -LiteralPath $cfg -Pattern '<apikey>([^<]+)</apikey>' -ErrorAction Stop)[0]
    if (-not $m) { Write-Host "  Syncthing: no API key in its config. $later"; return }
    $h = @{ 'X-API-Key' = $m.Matches[0].Groups[1].Value }   # read here, never printed
    # Assigned first: in PowerShell 5.1, Invoke-RestMethod sends a JSON array down a pipeline as one object,
    # so piping it straight into Where-Object would keep every device (and miss the connection below).
    $devs = Invoke-RestMethod -Uri "$SyncthingGui/rest/config/devices" -Headers $h -TimeoutSec 5
    $srv = @($devs | Where-Object { $_.name -match 'homelab' })[0]
    if (-not $srv) { Write-Host "  Syncthing: no device named like homelab. $later"; return }
    $conn = Invoke-RestMethod -Uri "$SyncthingGui/rest/system/connections" -Headers $h -TimeoutSec 5
    if (-not $conn.connections.($srv.deviceID).connected) {
      Write-Host "  Syncthing: homelab isn't connected now. The backup is safe here and syncs once it is. $later"; return
    }
    $null = Invoke-RestMethod -Method Post -Uri "$SyncthingGui/rest/db/scan?folder=$SyncthingFolder" -Headers $h -TimeoutSec 60
    Start-Sleep -Seconds 3
    $deadline = (Get-Date).AddSeconds(60)
    do {
      $c = Invoke-RestMethod -Uri "$SyncthingGui/rest/db/completion?folder=$SyncthingFolder&device=$($srv.deviceID)" -Headers $h -TimeoutSec 5
      if ($c.completion -ge 100) { Write-Host "  Syncthing: homelab ($($srv.name)) has all of $SyncthingFolder (100%)."; return }
      Start-Sleep -Seconds 2
    } while ((Get-Date) -lt $deadline)
    Write-Host ("  Syncthing: homelab is at {0:N0}% after a minute. The backup is safe here and keeps syncing. $later" -f $c.completion)
  } catch {
    Write-Host "  Syncthing: couldn't ask it ($($_.Exception.Message.Trim())). $later"
  }
}

# ---------- start ----------

$outDir = Join-Path $HOME 'paste-out'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$log = Join-Path $outDir "removegame-$stamp.txt"
Start-Transcript -Path $log | Out-Null
try {
  Write-Host ("Mode: " + $(if ($Apply) { 'APPLY (asks you to type delete before removing anything)' } else { 'dry run (no changes; add -Apply to make them)' }))
  foreach ($p in @($Ludusavi, $GamesRoot, $BackupRoot)) { if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" } }
  $items = @($Game | Where-Object { $_ -and $_.Trim() })
  if ($items.Count -eq 0) { throw 'Give one game: its folder, its shortcut, or its folder name in C:\Games.' }
  if ($items.Count -gt 1) { throw "One game per run, please (got $($items.Count): $($items -join ', '))." }

  # 1. Folder and title
  $in = Resolve-GameInput $items[0]
  if (-not $in) { return }
  $dir = $in.Dir; $folder = Split-Path $dir -Leaf
  Write-Host ""
  Write-Host "=== $folder ==="
  if ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    Write-Warning "  $dir is a link (junction or symlink) to somewhere else: remove it by hand."; return
  }

  $shortcuts = @(Get-AllShortcuts)
  $toGame = @($shortcuts | Where-Object {
      ($_.Target -and ((Test-Under $_.Target $dir) -or ($_.Target -ieq $dir))) -or
      (([IO.Path]::GetFileName($_.Target) -ieq 'ludusavi.exe') -and (
        ($_.Args -match ('--\s+"?' + [regex]::Escape($dir) + '\\')) -or
        (($w = Get-WrapInfo $_.Args $_.WorkDir) -and $w.Dir -and (($w.Dir.TrimEnd('\') -ieq $dir) -or (Test-Under $w.Dir $dir))))) })
  if ($in.Lnk -and -not ($toGame | Where-Object { $_.Path -ieq $in.Lnk })) {
    $toGame += [pscustomobject]@{ Path = $in.Lnk; Target = ''; Args = ''; WorkDir = '' }
  }
  $titles = @($toGame | Where-Object { $_.Args -match $wrapRx } | ForEach-Object { if ($_.Args -match $wrapRx) { $Matches[1] } })
  if ($in.Title) { $titles += $in.Title }
  $titles = @($titles | Select-Object -Unique)

  $title = $null; $how = ''
  if ($titles.Count -eq 1) { $title = $titles[0]; $how = 'from the wrapped shortcut' }
  elseif ($titles.Count -gt 1) { $title = Select-Option "The wrapped shortcuts to this folder name different titles. Which is this game's?" $titles; $how = 'picked' }
  else {
    $title = Find-Title $folder; $how = "Ludusavi's find"
    Write-Host "  No wrapped shortcut to this folder on this account's Desktop or Start menu. If the game is played from"
    Write-Host "  another Windows account, run removegame there instead, so that account's saves are backed up."
  }
  if ($title) { Write-Host "  Title:    $title ($how)" } else { Write-Host "  Title:    none: Ludusavi doesn't know this game, so it has no backup of its saves." }

  # 2. Running?
  $running = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.ExecutablePath -and (Test-Under $_.ExecutablePath $dir) })
  if ($running.Count) {
    Write-Warning ("  The game is running (" + (($running | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', ') + "). Quit it from inside the game, then run this again.")
    return
  }

  # 3. Saves
  $state = if ($title) { Get-SaveState $title } else { [pscustomobject]@{ Files = @(); Change = ''; Reg = 0 } }
  $backups = if ($title) { @(Get-Backups $title) } else { @() }
  $newest = if ($backups.Count) { $backups[-1] } else { $null }
  Write-Host ("  Saves:    $($state.Files.Count) files" + $(if ($state.Reg) { ", $($state.Reg) registry keys" } else { '' }) +
              $(if ($state.Change) { " (vs the newest backup: $($state.Change))" } else { '' }))
  Write-Host ("  Backups:  $($backups.Count)" + $(if ($newest) { ", newest $($newest['name']) at $($newest['when'])" } else { '' }))

  $uncovered = @(Get-UncoveredSaves $dir $state.Files)
  if ($uncovered.Count) {
    Write-Warning "  These files are in a save folder inside $dir, and Ludusavi doesn't back them up, so deleting the folder would lose them:"
    $uncovered | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
    if ($uncovered.Count -gt 10) { Write-Host "    ... and $($uncovered.Count - 10) more" }
    Write-Host "  Nothing removed. Set the game up with addgame (or fix its vn-manifest.yaml entry) so Ludusavi finds them, or copy them somewhere yourself."
    return
  }

  $needBackup = $false
  if ($state.Files.Count -gt 0 -and $state.Change -ne 'Same') {
    if ($backups.Count -eq 0) { $needBackup = $true }
    else {
      $newestWhen = ConvertTo-UtcTime $newest['when']
      $times = @($state.Files | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { (Get-Item -LiteralPath $_ -Force).LastWriteTimeUtc })
      if ($times.Count -eq 0) {
        Write-Warning "  Couldn't read the save files' times, so can't tell whether they're newer than the newest backup. Nothing removed."
        return
      }
      $newestLive = $times | Sort-Object | Select-Object -Last 1
      if ($newestLive -gt $newestWhen) { $needBackup = $true }
      else {
        Write-Warning ("  The live saves differ from the newest backup ($($newest['name'])), but none is newer than it (newest live file: " +
                       $newestLive.ToLocalTime().ToString('yyyy-MM-dd HH:mm') + "). That backup is probably the other laptop's.")
        Write-Host "  A backup now would make these older saves the newest. Nothing removed. Either:"
        Write-Host "    - start the game once from its wrapped shortcut (it restores the newest backup), quit, and run this again; or"
        Write-Host "    - if this laptop's saves are the ones to keep: ludusavi backup --force `"$title`", then run this again."
        return
      }
    }
  }
  if ($state.Files.Count -eq 0) {
    if ($backups.Count) { Write-Host "  No live saves found on this laptop; the backups stay, for a reinstall." }
    else { Write-Host "  No saves found and no backups: nothing to keep. (Played it? Then Ludusavi isn't finding its saves.)" }
  } elseif ($needBackup) {
    Write-Host "  Backup:   needed (the live saves are newer than the newest backup)."
  } else {
    Write-Host "  Backup:   not needed (the live saves are the same as the newest backup)."
  }

  # The plan
  $uninst = @(Get-UninstallEntries $dir)
  $sunApps = Join-Path $SunshineDir 'config\apps.json'
  $sunSync = Join-Path $PSScriptRoot 'sunshine-sync-apps.ps1'
  $sunApp = $null
  if ($title -and (Test-Path -LiteralPath $sunApps)) {
    try {
      $sunApp = @(([IO.File]::ReadAllText($sunApps) | ConvertFrom-Json).apps | Where-Object { $_.cmd -match $wrapRx -and $Matches[1] -eq $title }) | Select-Object -First 1
    } catch { Write-Warning "  Couldn't read $sunApps ($($_.Exception.Message.Trim()))." }
  }
  $bytes = (Get-ChildItem -LiteralPath $dir -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum

  Write-Host ""
  Write-Host "  Removes:"
  foreach ($s in $toGame) { Write-Host "    shortcut  $($s.Path)  (moved to $retireDir)" }
  if ($sunApp) {
    if (Test-Path -LiteralPath $sunSync) { Write-Host "    Sunshine  $($sunApp.name)  (with sunshine-sync-apps.ps1 -Remove; asks for admin)" }
    else { Write-Host "    Sunshine  $($sunApp.name): sunshine-sync-apps.ps1 isn't next to this script, so remove it in Sunshine's web UI" }
  }
  foreach ($u in $uninst) { Write-Host ("    entry     $($u.Name)  ($($u.Key), exported first" + $(if ($u.Machine) { '; asks for admin)' } else { ')' })) }
  Write-Host ("    folder    $dir  ({0:N2} GB, deleted for good)" -f ($bytes / 1GB))
  Write-Host "  Keeps:     $BackupRoot (all backups) and vn-manifest.yaml"

  if (-not $Apply) { Write-Host ""; Write-Host "Dry run: run again with -Apply (or use removegame) to do it."; return }

  # 3b. Back up and check
  if ($needBackup) {
    Write-Host ""
    Write-Host "  Backing up..."
    $r = Invoke-Ludusavi @('backup', '--force', $title)
    Write-Host ($r.Out.Trim() -replace '(?m)^', '    ')
    if ($r.Code -ne 0) { Write-Warning "  Backup failed (exit $($r.Code)): $($r.Err.Trim()). Nothing removed."; return }
  }
  if ($title -and $state.Files.Count -gt 0) {
    $after = Get-SaveState $title
    $backups = @(Get-Backups $title)
    if ($after.Change -ne 'Same' -or $backups.Count -eq 0) {
      Write-Warning "  After the backup, Ludusavi reports the live saves as '$($after.Change)' against the newest backup, not Same. Nothing removed."
      return
    }
    if (@(Get-UncoveredSaves $dir $after.Files).Count) { Write-Warning "  New save files appeared that Ludusavi doesn't back up. Nothing removed."; return }
    Write-Host "  Saves:    checked, the same as the newest backup, $($backups[-1]['name'])."
  }

  # 4. Syncthing
  Wait-SyncthingPush

  # 5. Confirm, then remove
  Write-Host ""
  Write-Host "  The game folder can't be brought back by this tool: keep the installer or archive if you'll want it again."
  if ((Read-Host "  Type delete to remove $folder (anything else stops)").Trim() -cne 'delete') { Write-Host "  Stopped. Nothing removed."; return }

  foreach ($s in $toGame) {
    New-Item -ItemType Directory -Force -Path $retireDir | Out-Null
    $dest = Join-Path $retireDir ([IO.Path]::GetFileName($s.Path))
    if (Test-Path -LiteralPath $dest) { $dest = Join-Path $retireDir ("$stamp-" + [IO.Path]::GetFileName($s.Path)) }
    $moved = $false; $elevated = $false
    try { Move-Item -LiteralPath $s.Path -Destination $dest -ErrorAction Stop; $moved = $true }
    catch {
      Write-Host "  $($s.Path) needs admin to move: approve the Windows prompt."
      $null = Invoke-Elevated ("Move-Item -LiteralPath " + (ConvertTo-PsLiteral $s.Path) + " -Destination " + (ConvertTo-PsLiteral $dest))
      $moved = (Test-Path -LiteralPath $dest) -and -not (Test-Path -LiteralPath $s.Path); $elevated = $true
    }
    if ($moved) {
      Write-Host "  Retired:  $($s.Path)"
      $undo.Add("Move-Item -LiteralPath '$dest' -Destination '$($s.Path)'" + $(if ($elevated) { '   # needs an admin PowerShell' } else { '' }))
    } else { Write-Warning "  Couldn't move $($s.Path). Delete it by hand." }
  }

  if ($sunApp -and (Test-Path -LiteralPath $sunSync)) {
    Write-Host "  Sunshine:"
    try { & $sunSync -Apply -Remove $title -SunshineDir $SunshineDir | ForEach-Object { Write-Host "  $_" } }
    catch { Write-Warning "  sunshine-sync-apps.ps1 failed: $($_.Exception.Message.Trim()). Remove $($sunApp.name) in Sunshine's web UI." }
  }

  $n = 0
  foreach ($u in $uninst) {
    $n++
    $bak = Join-Path $HOME "removegame-uninstall-$stamp-$n.reg"
    & reg.exe export $u.Key $bak /y | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "  Couldn't export $($u.Key), so it's left in place."; continue }
    if ($u.Machine) {
      Write-Host "  $($u.Name)'s entry is in HKLM: approve the Windows prompt."
      $null = Invoke-Elevated ("& reg.exe delete " + (ConvertTo-PsLiteral $u.Key) + " /f")
    } else { & reg.exe delete $u.Key /f | Out-Null }
    if (Test-Path -LiteralPath ("Registry::" + $u.Key)) { Write-Warning "  Couldn't delete $($u.Key). Its export is $bak." }
    else {
      Write-Host "  Entry:    removed $($u.Name) (export: $bak)"
      $undo.Add("reg import '$bak'" + $(if ($u.Machine) { '   # needs an admin PowerShell' } else { '' }))
    }
  }

  & cmd.exe /d /c rmdir /s /q "$dir"
  if (Test-Path -LiteralPath $dir) {
    $left = @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force -ErrorAction SilentlyContinue).Count
    Write-Warning "  $dir is still there with $left files (one open, or read-only?). The saves are backed up: delete the rest by hand."
  } else {
    Write-Host ("  Deleted:  $dir ({0:N2} GB)" -f ($bytes / 1GB))
  }

  Write-Host ""
  if ($undo.Count) {
    Write-Host "Undo, except the folder (run in this order):"
    for ($i = $undo.Count - 1; $i -ge 0; $i--) { Write-Host "  $($undo[$i])" }
  }
  if ($title) {
    Write-Host "To reinstall: put the game back in $dir (the same folder name), run addgame, and start it from the new"
    Write-Host "Desktop shortcut. The first launch restores the newest backup of '$title'."
  }
} finally {
  Stop-Transcript | Out-Null
  Write-Host "Log: $log"
}
