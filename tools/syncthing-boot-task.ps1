<#
.SYNOPSIS
  Starts this laptop's Syncthing at boot, so game saves sync whichever Windows account is signed in.

.DESCRIPTION
  Ludusavi in every account backs up into C:\GameSaves\ludusavi, which all accounts can write to.
  One Syncthing per laptop sends that folder to homelab. It must be one: two copies would
  fight over ports 8384 and 22000 and the same folder. SyncTrayzor starts Syncthing only when its
  own account signs in, so this script hands Syncthing to a scheduled task instead.

  Run it from an elevated PowerShell, as the account SyncTrayzor runs in (alice). Dry run by
  default; -Apply makes the changes:
    1. Registers the task "\Syncthing (save sync)": at startup, as -User, "Run whether user is
       logged on or not" without a stored password (S4U). It needs no password, and it has no
       network credentials, which Syncthing doesn't use. No time limit, runs on battery, restarts
       on failure. It runs the same syncthing.exe with the same home folder SyncTrayzor used, so
       the device ID, keys and config don't change and homelab needs no change.
    2. Removes SyncTrayzor's autostart (HKCU Run value "SyncTrayzor"), after a reg export.
    3. Moves the Public Desktop SyncTrayzor.lnk to ~\synctrayzor-retired-<date>\. Starting
       SyncTrayzor by hand later does no harm: its Syncthing finds the home folder locked and exits.
    4. Puts "Save sync status.url" (the local GUI, http://127.0.0.1:8384/) on the Public Desktop,
       so every account sees it. Use it in place of SyncTrayzor's window: before shutting down
       to switch laptops, wait until homelab shows "Up to Date".
    5. Stops SyncTrayzor and its Syncthing (Syncthing through its REST API; the API key is read
       from config.xml and never printed), starts the task, and checks that Syncthing is up, who
       it runs as, and which devices are connected.
  It prints undo lines at the end.
#>
[CmdletBinding()]
param(
  [switch]$Apply,
  [string]$User         = $env:USERNAME,
  [string]$SyncthingExe = '',
  [string]$HomeDir      = '',
  [string]$TaskName     = 'Syncthing (save sync)'
)

$ErrorActionPreference = 'Stop'
$date = Get-Date -Format 'yyyyMMdd'
$profileDir = "C:\Users\$User"
if (-not $SyncthingExe) { $SyncthingExe = "$profileDir\AppData\Roaming\SyncTrayzor\syncthing.exe" }
if (-not $HomeDir)      { $HomeDir      = "$profileDir\AppData\Local\Syncthing" }
$publicDesktop = 'C:\Users\Public\Desktop'
$retireDir     = Join-Path $HOME "synctrayzor-retired-$date"
$runBak        = Join-Path $HOME "synctrayzor-run.bak-$date.reg"
$statusUrl     = Join-Path $publicDesktop 'Save sync status.url'
$gui           = 'http://127.0.0.1:8384'
$undo          = New-Object System.Collections.Generic.List[string]

function Get-ApiKey {
  $m = Select-String -Path "$HomeDir\config.xml" -Pattern '<apikey>([^<]+)</apikey>' | Select-Object -First 1
  if ($m) { $m.Matches[0].Groups[1].Value } else { $null }
}
function Invoke-St([string]$Method, [string]$Path) {
  Invoke-RestMethod -Method $Method -Uri "$gui$Path" -Headers @{ 'X-API-Key' = (Get-ApiKey) } -TimeoutSec 5
}
function Get-StProcesses {
  Get-CimInstance Win32_Process -Filter "Name = 'syncthing.exe'" -ErrorAction SilentlyContinue | ForEach-Object {
    # A process that exits between the two calls (as during a shutdown) is skipped.
    try { $o = Invoke-CimMethod -InputObject $_ -MethodName GetOwner -ErrorAction Stop } catch { return }
    [pscustomobject]@{ Pid = $_.ProcessId; Session = $_.SessionId; Owner = "$($o.Domain)\$($o.User)"; Path = $_.ExecutablePath }
  }
}

# ---------- checks (read-only) ----------
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
"elevated:        $elevated"
"user:            $env:COMPUTERNAME\$User (running as $env:USERNAME)"
"syncthing.exe:   $SyncthingExe  exists=$(Test-Path $SyncthingExe)"
"home:            $HomeDir  config.xml=$(Test-Path "$HomeDir\config.xml")"
if (Test-Path $SyncthingExe) { "version:         " + ((& $SyncthingExe --version) -split ' ')[1] }
"task exists:     " + [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)
$runVal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).SyncTrayzor
"Run SyncTrayzor: " + $(if ($runVal) { $runVal } else { '(none)' })
"Public lnk:      " + (Test-Path "$publicDesktop\SyncTrayzor.lnk")
"running now:"
Get-StProcesses | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { $_.TrimEnd() }

if (-not (Test-Path $SyncthingExe) -or -not (Test-Path "$HomeDir\config.xml")) { throw 'syncthing.exe or its config.xml is missing: pass -SyncthingExe / -HomeDir.' }
if (-not $Apply) { "`nDry run. Run again with -Apply, from an elevated PowerShell."; return }
if (-not $elevated) { throw 'Registering an S4U task and writing the Public Desktop need an elevated PowerShell.' }
if ($User -ne $env:USERNAME) { "Note: -User is not the account running this, so the Run value of $User is left alone." }

# ---------- 1. the task ----------
$argLine = "serve --no-browser --home=`"$HomeDir`" --log-file=`"$HomeDir\syncthing.log`""
$action    = New-ScheduledTaskAction -Execute $SyncthingExe -Argument $argLine -WorkingDirectory $HomeDir
$trigger   = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\$User" -LogonType S4U -RunLevel Limited
$settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
               -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) `
               -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings `
  -Description 'One Syncthing per laptop for C:\GameSaves\ludusavi (tools/syncthing-boot-task.ps1 in the Playbook).' -Force | Out-Null
"registered:      \$TaskName -> $SyncthingExe $argLine"
$undo.Add("Stop-ScheduledTask '$TaskName'; Unregister-ScheduledTask '$TaskName' -Confirm:`$false")

# ---------- 2. SyncTrayzor autostart ----------
if ($runVal -and $User -eq $env:USERNAME) {
  reg export 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' $runBak /y | Out-Null
  Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name SyncTrayzor
  "removed Run value SyncTrayzor (key exported to $runBak)"
  $undo.Add("reg import `"$runBak`"")
}

# ---------- 3. Public Desktop SyncTrayzor.lnk ----------
if (Test-Path "$publicDesktop\SyncTrayzor.lnk") {
  New-Item -ItemType Directory -Force $retireDir | Out-Null
  Move-Item "$publicDesktop\SyncTrayzor.lnk" $retireDir
  "moved SyncTrayzor.lnk to $retireDir"
  $undo.Add("Move-Item `"$retireDir\SyncTrayzor.lnk`" '$publicDesktop'")
}

# ---------- 4. status shortcut ----------
if (-not (Test-Path $statusUrl)) {
  [IO.File]::WriteAllText($statusUrl, "[InternetShortcut]`r`nURL=$gui/`r`n", (New-Object Text.ASCIIEncoding))
  "created $statusUrl"
  $undo.Add("Remove-Item `"$statusUrl`"")
}

# ---------- 5. hand over ----------
Get-Process SyncTrayzor -ErrorAction SilentlyContinue | Stop-Process -Force
if (Get-StProcesses) {
  try { Invoke-St POST '/rest/system/shutdown' | Out-Null; 'asked the running Syncthing to shut down' } catch { 'REST shutdown failed: ' + $_.Exception.Message }
  for ($i = 0; $i -lt 30 -and (Get-StProcesses); $i++) { Start-Sleep 1 }
  if (Get-StProcesses) { 'still running after 30 s, stopping it'; Get-Process syncthing -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 2 }
}
Start-ScheduledTask -TaskName $TaskName
$ok = $false
for ($i = 0; $i -lt 60; $i++) {
  try { if ((Invoke-RestMethod "$gui/rest/noauth/health" -TimeoutSec 2).status -eq 'OK') { $ok = $true; break } } catch {}
  Start-Sleep 1
}
"health OK:       $ok"
$t = Get-ScheduledTask -TaskName $TaskName
"task state:      $($t.State); last result $((Get-ScheduledTaskInfo -TaskName $TaskName).LastTaskResult)"
"running now:"
Get-StProcesses | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { $_.TrimEnd() }
if ($ok) {
  Start-Sleep 10   # give the connections a moment
  $names = @{}; (Invoke-St GET '/rest/config/devices') | ForEach-Object { $names[$_.deviceID] = $_.name }
  $c = Invoke-St GET '/rest/system/connections'
  $c.connections.PSObject.Properties | ForEach-Object { "device {0,-14} connected={1} {2}" -f $names[$_.Name], $_.Value.connected, $_.Value.address }
  $s = Invoke-St GET '/rest/db/status?folder=ludusavi'
  "folder ludusavi: state=$($s.state) needFiles=$($s.needFiles) errors=$($s.errors)"
}

"`nUndo (elevated PowerShell), then start SyncTrayzor:"
$undo | ForEach-Object { "  $_" }
