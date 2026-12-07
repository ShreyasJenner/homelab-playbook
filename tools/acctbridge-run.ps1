<#
.SYNOPSIS
  Runs one step as another Windows account on this laptop, through its AcctBridge task, and prints the output.

.DESCRIPTION
  Run it unelevated, as the caller (the account Claude runs in). It writes the step to
  C:\ProgramData\AcctBridge\as-<Target>\in\step.ps1, starts the task \AcctBridge\as-<Target> with
  schtasks /run, waits for out\done.txt, prints out\done.txt and out\step.txt, and empties step.ps1.
  The task's runner (tools/acctbridge-runner.ps1) runs the step as <Target> with a reduced token:
  Medium integrity, Administrators deny-only, no admin rights. The step runs in session 0 with no
  window, so it can't show anything or wait for input. DPAPI (and so Git Credential Manager and
  saved Windows credentials) doesn't work in it; HKCU, the profile and ~\.ssh do.
  Set up a direction once with tools/acctbridge-setup.ps1. Exit code 0 when done.txt says status=ok.

.EXAMPLE
  powershell -NoProfile -File tools\acctbridge-run.ps1 -Target alice -Command 'whoami; Get-ChildItem ~\Documents | Select-Object -First 3'
.EXAMPLE
  powershell -NoProfile -File tools\acctbridge-run.ps1 -Target ShreyasJenner -File .\step.ps1
#>
[CmdletBinding(DefaultParameterSetName = 'Command')]
param(
  [Parameter(Mandatory = $true)][string]$Target,
  [Parameter(Mandatory = $true, ParameterSetName = 'Command')][string]$Command,
  [Parameter(Mandatory = $true, ParameterSetName = 'File')][string]$File,
  [int]$TimeoutSec = 120
)
$ErrorActionPreference = 'Stop'
$base = "C:\ProgramData\AcctBridge\as-$Target"
$task = "\AcctBridge\as-$Target"
if (-not (Test-Path -LiteralPath "$base\in")) { throw "No AcctBridge folder for $Target ($base). Set it up with tools/acctbridge-setup.ps1." }
$info = Get-ScheduledTask -TaskPath '\AcctBridge\' -TaskName "as-$Target"
if ($info.State -eq 'Disabled') { throw "$task is disabled." }
if ($info.State -eq 'Running') { throw "$task is already running a step; wait for it." }
if ($PSCmdlet.ParameterSetName -eq 'File') { $Command = Get-Content -LiteralPath $File -Raw }
# UTF-8 with a BOM, so PowerShell 5.1 reads non-ASCII text right on a ja-JP system locale too.
Set-Content -LiteralPath "$base\in\step.ps1" -Value $Command -Encoding UTF8
$t0 = Get-Date
schtasks /run /tn $task | Out-Null
if ($LASTEXITCODE -ne 0) { throw "schtasks /run $task failed ($LASTEXITCODE)." }
$deadline = $t0.AddSeconds($TimeoutSec)
$done = $null
while ((Get-Date) -lt $deadline) {
  $d = Get-Item -LiteralPath "$base\out\done.txt" -ErrorAction SilentlyContinue
  if ($d -and $d.LastWriteTime -gt $t0) { $done = $d; break }
  Start-Sleep -Milliseconds 500
}
if (-not $done) {
  Write-Warning "No done.txt after $TimeoutSec s; the step may still be running. step.ps1 is left in place."
  exit 2
}
$status = (Get-Content -LiteralPath $done.FullName -Raw).Trim()
Get-Content -LiteralPath "$base\out\step.txt" -ErrorAction SilentlyContinue
"[$Target] $status"
Set-Content -LiteralPath "$base\in\step.ps1" -Value '' -Encoding Ascii
if ($status -like 'status=ok *') { exit 0 } else { exit 1 }
