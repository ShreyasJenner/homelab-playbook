<#
.SYNOPSIS
  Lets another Windows account on this laptop run steps as this account, unelevated, with no password stored.

.DESCRIPTION
  Run it from an elevated PowerShell. -Target is the account steps will run as; it defaults to the
  account running this. -Caller is the account that may run steps (the one Claude runs in). For a
  -Target other than the account running this, -Apply asks for the target's password: Windows lets
  an administrator register an S4U task for another account only with its password (MS-TSCH
  3.2.5.1.1). It's checked before anything changes, used once to register the task and not stored,
  and the task stays S4U (follow-up 106; tried on the Omen 2026-12-07). So the caller can set up
  its own direction without signing in as the target. Dry run by default; -Apply makes the changes:
    1. C:\ProgramData\AcctBridge\as-<target>\ with inheritance removed: SYSTEM and Administrators
       Full, target and caller Read & execute; in\ also gives the caller Modify, out\ the target.
       tmp\ inherits only that: the runner's TEMP while it compiles, which only admins can write.
    2. runner.ps1, copied from acctbridge-runner.ps1 next to this script. Only admins can change it.
    3. The task \AcctBridge\as-<target>: no trigger, runs the runner as the target with the S4U
       logon type ("run whether user is logged on or not", no stored password), 30-minute limit,
       one instance at a time.
    4. The task's DACL: SYSTEM and Administrators Full, the caller read and execute (FRFX), so the
       caller's unelevated token can start it. Task Scheduler adds a read entry for the target.
  Why the runner matters: an S4U task for an admin account gets the account's FULL admin token,
  whatever its RunLevel says (verified on the Omen, 2026-12-06). The runner starts each step with a
  Safer "normal user" token at Medium integrity, and runs nothing if it can't make one. Never point
  the task at anything else.
  The caller then runs steps with tools/acctbridge-run.ps1. Undo lines are printed at the end.
  Playbook: docs/research/second-windows-account-commands.md, "Trial results".
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$Caller,
  [string]$Target = $env:USERNAME,
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
$target = $Target
$root = 'C:\ProgramData\AcctBridge'
$base = "$root\as-$target"
$taskName = "as-$target"
$src = Join-Path $PSScriptRoot 'acctbridge-runner.ps1'

"whoami: $(whoami)"
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $elevated) { throw 'Run this from an elevated PowerShell.' }
if ($Caller -eq $target) { throw "-Caller must be the other account, not $target." }
$tSid = (Get-LocalUser -Name $target).SID.Value
$cSid = (Get-LocalUser -Name $Caller).SID.Value
if (-not (Test-Path -LiteralPath $src)) { throw "Runner not found: $src" }
if (Test-Path -LiteralPath $base) { throw "$base already exists; stopping." }
if (Get-ScheduledTask -TaskPath '\AcctBridge\' -TaskName $taskName -ErrorAction SilentlyContinue) { throw "Task \AcctBridge\$taskName already exists; stopping." }
"target $target ($tSid), caller $Caller ($cSid)$(if ($target -ne $env:USERNAME) { "; -Apply will ask for $target's password" })"
"runner SHA-256 (CRs stripped): $(
  $b = [IO.File]::ReadAllBytes($src) | Where-Object { $_ -ne 13 }
  -join ([Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]$b) | ForEach-Object { $_.ToString('X2') }))"

if (-not $Apply) {
  "Dry run. With -Apply this creates $base (in\, out\, tmp\, runner.ps1) and the S4U task \AcctBridge\$taskName, and lets $Caller run it."
  return
}

$password = $null   # only for another target: checked first, used once at registration, never stored or printed
if ($target -ne $env:USERNAME) {
  # Asked for and checked before anything changes, so a wrong or cancelled password changes nothing.
  $cred = Get-Credential -UserName "$env:COMPUTERNAME\$target" -Message "$target's password, to register the AcctBridge task for it (checked, not stored)"
  if (-not $cred) { throw 'No password given: nothing was changed.' }
  $password = $cred.GetNetworkCredential().Password; $cred = $null
  Add-Type -AssemblyName System.DirectoryServices.AccountManagement
  $ctx = New-Object System.DirectoryServices.AccountManagement.PrincipalContext 'Machine'
  try { if (-not $ctx.ValidateCredentials($target, $password)) { $password = $null; throw "That isn't $target's password: nothing was changed." } } finally { $ctx.Dispose() }
}

New-Item -ItemType Directory -Force -Path "$base\in", "$base\out", "$base\tmp" | Out-Null
if (-not (Get-Acl -LiteralPath $root).AreAccessRulesProtected) {
  icacls $root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F'
}
icacls $base /grant "*${tSid}:(OI)(CI)RX" "*${cSid}:(OI)(CI)RX"
icacls "$base\in" /grant "*${cSid}:(OI)(CI)M"
icacls "$base\out" /grant "*${tSid}:(OI)(CI)M"
Copy-Item -LiteralPath $src -Destination "$base\runner.ps1"

# Through the Task Scheduler COM API, because Register-ScheduledTask can't pass a password with an
# S4U principal. With a password this is the "Do not store password" registration: the task stays
# S4U, and on the Omen no SYSTEM credential was stored (2026-12-07). For this account, no password.
$svc = New-Object -ComObject Schedule.Service
$svc.Connect()
try { $folder = $svc.GetFolder('\AcctBridge') } catch { $folder = $svc.GetFolder('\').CreateFolder('AcctBridge') }
$def = $svc.NewTask(0)
$def.RegistrationInfo.Description = "Runs $base\in\step.ps1 as $target with a reduced token; $Caller may run it"
$def.Principal.UserId    = "$env:COMPUTERNAME\$target"
$def.Principal.LogonType = 2   # TASK_LOGON_S4U
$def.Principal.RunLevel  = 0   # TASK_RUNLEVEL_LUA (Limited)
$a = $def.Actions.Create(0); $a.Path = 'powershell.exe'; $a.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$base\runner.ps1`""; $a.WorkingDirectory = $base
$st = $def.Settings
$st.DisallowStartIfOnBatteries = $false; $st.StopIfGoingOnBatteries = $false
$st.ExecutionTimeLimit = 'PT30M'; $st.MultipleInstances = 2   # IgnoreNew
try { $null = $folder.RegisterTaskDefinition($taskName, $def, 2, "$env:COMPUTERNAME\$target", $password, 2) }   # 2 = create
finally { $password = $null }
$task = $folder.GetTask($taskName)
$task.SetSecurityDescriptor("D:(A;;FA;;;SY)(A;;FA;;;BA)(A;;FRFX;;;$cSid)", 0)
"Task DACL: $($task.GetSecurityDescriptor(4))"
$t = Get-ScheduledTask -TaskPath '\AcctBridge\' -TaskName $taskName
"Task: $($t.TaskPath)$($t.TaskName) state=$($t.State) user=$($t.Principal.UserId) logon=$($t.Principal.LogonType)"
icacls $base /t
''
'Check, as the caller, unelevated (expect S-1-5-32-544 "Group used for deny only" and S-1-16-8192, Medium):'
"  & tools\acctbridge-run.ps1 -Target $target -Command 'whoami; whoami /groups /fo csv | ConvertFrom-Csv | Where-Object { `$_.SID -match ''^S-1-5-32-544|^S-1-16-'' } | ForEach-Object { ""`$(`$_.SID) `$(`$_.Attributes)"" }'"
'Undo (elevated):'
"  Unregister-ScheduledTask -TaskPath '\AcctBridge\' -TaskName '$taskName' -Confirm:`$false; Remove-Item -LiteralPath '$base' -Recurse -Force"
"  If no other as-* task is left: `$s = New-Object -ComObject Schedule.Service; `$s.Connect(); `$s.GetFolder('\').DeleteFolder('AcctBridge', 0); Remove-Item -LiteralPath '$root' -Recurse -Force"
