<#
.SYNOPSIS
  Starts this laptop's Syncthing at boot, so game saves sync whichever Windows account is signed in.

.DESCRIPTION
  Ludusavi in every account backs up into C:\GameSaves\ludusavi, which all accounts can write to.
  One Syncthing per laptop sends that folder to homelab. It must be one: two copies would
  fight over ports 8384 and 22000 and the same folder. SyncTrayzor starts Syncthing only when its
  own account signs in, so this script hands Syncthing to a scheduled task instead.

  Run it from an elevated PowerShell. Dry run by default; -Apply makes the changes. -User is the
  account SyncTrayzor runs in (alice), and the task runs as it. It defaults to the account running
  this. For another account, -Apply asks for that account's password: Windows lets an
  administrator register an S4U task for another account only with its password (MS-TSCH
  3.2.5.1.1). The password is checked when the task is registered and isn't stored, and the task
  stays S4U (follow-up 106, tried on the Omen 2026-12-07).
    1. Registers the task "\Syncthing (save sync)": at startup, as -User, "Run whether user is
       logged on or not" without a stored password (S4U). It needs no password, and it has no
       network credentials, which Syncthing doesn't use. No time limit, runs on battery, restarts
       on failure. It runs the same syncthing.exe with the same home folder SyncTrayzor used, so
       the device ID, keys and config don't change and homelab needs no change.
       An S4U task for an administrator gets the full admin token, whatever its RunLevel (incident
       2026-12-06, AcctBridge). So the task doesn't run syncthing.exe itself: it runs
       syncthing-launch.ps1 (next to this script), which starts Syncthing with a reduced token,
       Medium integrity and Administrators deny-only. The launcher is copied to -LauncherDir
       (C:\ProgramData\SyncthingBoot), which only Administrators and SYSTEM can change, because the
       task runs it with the admin token. Re-running -Apply replaces an older task that ran
       syncthing.exe directly.
    2. Removes SyncTrayzor's autostart (HKCU Run value "SyncTrayzor"), after a reg export. Only
       when -User is the account running this; otherwise remove it later, signed in as -User.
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
  [string]$TaskName     = 'Syncthing (save sync)',
  [string]$LauncherDir  = 'C:\ProgramData\SyncthingBoot'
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
$launcherSrc   = Join-Path $PSScriptRoot 'syncthing-launch.ps1'
$launcher      = Join-Path $LauncherDir 'syncthing-launch.ps1'

# Integrity level of a process (Medium, High, System), read from its token.
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class StTokIL {
  [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(uint a, bool i, int pid);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool GetTokenInformation(IntPtr t, int c, IntPtr b, int l, out int r);
  [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthority(IntPtr sid, uint n);
  [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthorityCount(IntPtr sid);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  public static string Get(int pid) {
    IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return "OpenProcess failed " + Marshal.GetLastWin32Error();
    IntPtr t; if (!OpenProcessToken(p, 8, out t)) { int e = Marshal.GetLastWin32Error(); CloseHandle(p); return "OpenProcessToken failed " + e; }
    int len; GetTokenInformation(t, 25, IntPtr.Zero, 0, out len); IntPtr b = Marshal.AllocHGlobal(len);
    try {
      if (!GetTokenInformation(t, 25, b, len, out len)) return "GetTokenInformation failed " + Marshal.GetLastWin32Error();
      IntPtr sid = Marshal.ReadIntPtr(b); int n = Marshal.ReadByte(GetSidSubAuthorityCount(sid));
      int rid = Marshal.ReadInt32(GetSidSubAuthority(sid, (uint)(n - 1)));
      switch (rid) { case 0x2000: return "Medium"; case 0x3000: return "High"; case 0x4000: return "System"; default: return "0x" + rid.ToString("X4"); }
    } finally { Marshal.FreeHGlobal(b); CloseHandle(t); CloseHandle(p); }
  }
}
'@
function Get-Sha([string]$f) {   # SHA-256 with CRs stripped, so CRLF and LF copies compare equal
  $b = [IO.File]::ReadAllBytes($f) | Where-Object { $_ -ne 13 }
  -join ([Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]$b) | ForEach-Object { $_.ToString('X2') })
}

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
    [pscustomobject]@{ Pid = $_.ProcessId; Session = $_.SessionId; Owner = "$($o.Domain)\$($o.User)"; Integrity = [StTokIL]::Get([int]$_.ProcessId); Path = $_.ExecutablePath }
  }
}

# ---------- checks (read-only) ----------
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
"elevated:        $elevated"
"user:            $env:COMPUTERNAME\$User (running as $env:USERNAME)"
"syncthing.exe:   $SyncthingExe  exists=$(Test-Path $SyncthingExe)"
"home:            $HomeDir  config.xml=$(Test-Path "$HomeDir\config.xml")"
if (Test-Path $SyncthingExe) { "version:         " + ((& $SyncthingExe --version) -split ' ')[1] }
try {
  $isAdmin = [bool](Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | Where-Object { $_.Name -eq "$env:COMPUTERNAME\$User" })
  "admin:           $User is in Administrators: $isAdmin (S4U needs 'Log on as a batch job', which Administrators have)"
} catch { "admin:           couldn't list Administrators: $($_.Exception.Message)" }
"launcher (repo): $launcherSrc  exists=$(Test-Path $launcherSrc)$(if (Test-Path $launcherSrc) { '  sha256 ' + (Get-Sha $launcherSrc) })"
"launcher (inst): $launcher  exists=$(Test-Path $launcher)$(if (Test-Path $launcher) { '  sha256 ' + (Get-Sha $launcher) })"
$oldTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
"task exists:     " + [bool]$oldTask + $(if ($oldTask) { "  state $($oldTask.State), runs $($oldTask.Actions[0].Execute) $($oldTask.Actions[0].Arguments)" })
$runVal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).SyncTrayzor
"Run SyncTrayzor: " + $(if ($runVal) { $runVal } else { '(none)' })
"Public lnk:      " + (Test-Path "$publicDesktop\SyncTrayzor.lnk")
"running now:"
Get-StProcesses | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { $_.TrimEnd() }

if (-not (Test-Path $SyncthingExe) -or -not (Test-Path "$HomeDir\config.xml")) { throw 'syncthing.exe or its config.xml is missing: pass -SyncthingExe / -HomeDir.' }
if (-not (Test-Path $launcherSrc)) { throw "syncthing-launch.ps1 must sit next to this script ($launcherSrc)." }
if (-not $Apply) { "`nDry run. Run again with -Apply, from an elevated PowerShell."; return }
if (-not $elevated) { throw 'Registering an S4U task and writing the Public Desktop need an elevated PowerShell.' }
$password = $null   # only for another account: checked at registration, never stored or printed
if ($User -ne $env:USERNAME) {
  "Note: -User is not the account running this, so the Run value of $User is left alone."
  # Asked for and checked before anything changes, so a wrong or cancelled password changes nothing.
  $cred = Get-Credential -UserName "$env:COMPUTERNAME\$User" -Message "$User's password, to register the S4U task for it (checked, not stored)"
  if (-not $cred) { throw 'No password given: nothing was changed.' }
  $password = $cred.GetNetworkCredential().Password; $cred = $null
  Add-Type -AssemblyName System.DirectoryServices.AccountManagement
  $ctx = New-Object System.DirectoryServices.AccountManagement.PrincipalContext 'Machine'
  try { if (-not $ctx.ValidateCredentials($User, $password)) { $password = $null; throw "That isn't $User's password: nothing was changed." } } finally { $ctx.Dispose() }
}

# ---------- 1. the launcher and the task ----------
$newDir = -not (Test-Path $LauncherDir)
if (-not $newDir) {   # any user can create a folder in ProgramData, and its owner could change its ACL
  $owner = (Get-Acl -LiteralPath $LauncherDir).Owner
  if ($owner -notin @('BUILTIN\Administrators', 'NT AUTHORITY\SYSTEM')) { throw "$LauncherDir exists and is owned by $owner, not Administrators: check it and delete it first." }
}
New-Item -ItemType Directory -Force $LauncherDir | Out-Null
# Only SYSTEM and Administrators may change it; Users may read and run it.
icacls $LauncherDir /setowner '*S-1-5-32-544' | Out-Null
icacls $LauncherDir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
if ((Test-Path $launcher) -and -not $newDir) { Copy-Item -LiteralPath $launcher "$launcher.bak-$date" -Force; "backed up the installed launcher to $launcher.bak-$date" }
Copy-Item -LiteralPath $launcherSrc $launcher -Force
if ((Get-Sha $launcher) -ne (Get-Sha $launcherSrc)) { throw 'the installed launcher differs from the repo copy' }
"installed:       $launcher  sha256 $(Get-Sha $launcher)"
icacls $LauncherDir | Out-String | ForEach-Object { $_.TrimEnd() }
if ($newDir) { $undo.Add("Remove-Item -Recurse -Force '$LauncherDir'") }

$argLine = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$launcher`" -SyncthingExe `"$SyncthingExe`" -HomeDir `"$HomeDir`""
# Through the Task Scheduler COM API, because Register-ScheduledTask can't pass a password with an
# S4U principal. With a password this is the "Do not store password" registration: the task stays
# S4U, and on the Omen no SYSTEM credential was stored (2026-12-07). Without one (this account) it's
# the same as before.
$svc = New-Object -ComObject Schedule.Service; $svc.Connect()
$def = $svc.NewTask(0)
$def.RegistrationInfo.Description = 'One Syncthing per laptop for C:\GameSaves\ludusavi (tools/syncthing-boot-task.ps1 in the Playbook).'
$def.Principal.UserId    = "$env:COMPUTERNAME\$User"
$def.Principal.LogonType = 2   # TASK_LOGON_S4U
$def.Principal.RunLevel  = 0   # TASK_RUNLEVEL_LUA (Limited)
$null = $def.Triggers.Create(8)   # TASK_TRIGGER_BOOT
$a = $def.Actions.Create(0); $a.Path = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"; $a.Arguments = $argLine; $a.WorkingDirectory = $HomeDir
$st = $def.Settings
$st.DisallowStartIfOnBatteries = $false; $st.StopIfGoingOnBatteries = $false; $st.StartWhenAvailable = $true
$st.ExecutionTimeLimit = 'PT0S'; $st.RestartCount = 3; $st.RestartInterval = 'PT1M'; $st.MultipleInstances = 2   # IgnoreNew
try { $null = $svc.GetFolder('\').RegisterTaskDefinition($TaskName, $def, 6, "$env:COMPUTERNAME\$User", $password, 2) }   # 6 = create or update
finally { $password = $null }
"registered:      \$TaskName -> powershell.exe $argLine"
if ($oldTask) {
  $undo.Add("the task existed before and was replaced: to go back, re-register it with its old action, $($oldTask.Actions[0].Execute) $($oldTask.Actions[0].Arguments)")
} else {
  $undo.Add("Stop-ScheduledTask '$TaskName'; Unregister-ScheduledTask '$TaskName' -Confirm:`$false")
}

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
if ((Get-ScheduledTask -TaskName $TaskName).State -eq 'Running') { Stop-ScheduledTask -TaskName $TaskName; Start-Sleep 2 }
Start-ScheduledTask -TaskName $TaskName
$ok = $false
for ($i = 0; $i -lt 60; $i++) {
  try { if ((Invoke-RestMethod "$gui/rest/noauth/health" -TimeoutSec 2).status -eq 'OK') { $ok = $true; break } } catch {}
  Start-Sleep 1
}
"health OK:       $ok"
$t = Get-ScheduledTask -TaskName $TaskName
"task state:      $($t.State); last result $((Get-ScheduledTaskInfo -TaskName $TaskName).LastTaskResult)"
"running now (expect Integrity Medium):"
Get-StProcesses | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { $_.TrimEnd() }
"launch.log:"
Get-Content (Join-Path $LauncherDir 'launch.log') -Tail 3 -ErrorAction SilentlyContinue | ForEach-Object { "  $_" }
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
