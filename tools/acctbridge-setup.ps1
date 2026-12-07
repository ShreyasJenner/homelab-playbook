<#
.SYNOPSIS
  Lets another Windows account on this laptop run steps as this account, unelevated, with no password stored.

.DESCRIPTION
  Run it signed in as the TARGET (the account steps will run as), from an elevated PowerShell.
  -Caller is the account that may run steps (the one Claude runs in). Dry run by default; -Apply
  makes the changes:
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
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
$target = $env:USERNAME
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
"target $target ($tSid), caller $Caller ($cSid)"
"runner SHA-256 (CRs stripped): $(
  $b = [IO.File]::ReadAllBytes($src) | Where-Object { $_ -ne 13 }
  -join ([Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]$b) | ForEach-Object { $_.ToString('X2') }))"

if (-not $Apply) {
  "Dry run. With -Apply this creates $base (in\, out\, tmp\, runner.ps1) and the S4U task \AcctBridge\$taskName, and lets $Caller run it."
  return
}

New-Item -ItemType Directory -Force -Path "$base\in", "$base\out", "$base\tmp" | Out-Null
if (-not (Get-Acl -LiteralPath $root).AreAccessRulesProtected) {
  icacls $root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F'
}
icacls $base /grant "*${tSid}:(OI)(CI)RX" "*${cSid}:(OI)(CI)RX"
icacls "$base\in" /grant "*${cSid}:(OI)(CI)M"
icacls "$base\out" /grant "*${tSid}:(OI)(CI)M"
Copy-Item -LiteralPath $src -Destination "$base\runner.ps1"

$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$base\runner.ps1`"" -WorkingDirectory $base
$principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\$target" -LogonType S4U -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskPath '\AcctBridge\' -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Description "Runs $base\in\step.ps1 as $target with a reduced token; $Caller may run it" | Out-Null
$svc = New-Object -ComObject Schedule.Service
$svc.Connect()
$task = $svc.GetFolder('\AcctBridge').GetTask($taskName)
$task.SetSecurityDescriptor("D:(A;;FA;;;SY)(A;;FA;;;BA)(A;;FRFX;;;$cSid)", 0)
"Task DACL: $($task.GetSecurityDescriptor(4))"
$t = Get-ScheduledTask -TaskPath '\AcctBridge\' -TaskName $taskName
"Task: $($t.TaskPath)$($t.TaskName) state=$($t.State) user=$($t.Principal.UserId) logon=$($t.Principal.LogonType)"
icacls $base /t
''
'Check, as the caller, unelevated (expect Medium and Administrators "deny only"):'
"  & tools\acctbridge-run.ps1 -Target $target -Command 'whoami; whoami /groups | Select-String ''Mandatory Label|BUILTIN\\Administrators'''"
'Undo (elevated):'
"  Unregister-ScheduledTask -TaskPath '\AcctBridge\' -TaskName '$taskName' -Confirm:`$false; Remove-Item -LiteralPath '$base' -Recurse -Force"
"  If no other as-* task is left: `$s = New-Object -ComObject Schedule.Service; `$s.Connect(); `$s.GetFolder('\').DeleteFolder('AcctBridge', 0); Remove-Item -LiteralPath '$root' -Recurse -Force"
