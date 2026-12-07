# Research: registering an S4U task for another account

```
Question:   Why can't an elevated administrator register an S4U scheduled task whose principal is
            another account, and is there a sound way to do it without the target signing in?
Researched: 2026-12-07, from Microsoft Learn (Task Scheduler: Security Contexts for Tasks, Task
            Security Hardening, ITaskFolder::RegisterTaskDefinition, TASK_LOGON_TYPE; the [MS-TSCH]
            protocol spec: Task Registration Security Checks, SchRpcRegisterTask, product behavior
            notes; LsaLogonUser; the user rights "Log on as a batch job" and "Act as part of the
            operating system"; schtasks create; Register-ScheduledTask; the archived "Task Security
            Context"; Group Policy Preferences), a Microsoft troubleshooting article and a Microsoft
            security bulletin KB. No host access.
Fits:       both laptops' Windows, tools/syncthing-boot-task.ps1 and tools/acctbridge-setup.ps1
```

On 2026-12-06, on the Omen (Windows 11 Home Single Language, build 26300), `guest` ran `tools/syncthing-boot-task.ps1 -User alice -Apply` from an elevated PowerShell. `guest` and `alice` are both local Administrators. The script stopped at `Register-ScheduledTask` with "Access is denied" (`0x80070005`). The task's principal was `alice`, `LogonType S4U`, `RunLevel Limited`, with no password. Signed in as `alice`, the same script registered the task ([incident](../incidents/2026-12-06-s4u-task-register-denied-for-other-account.md)). The same week, an S4U task for an admin account ran with that account's full admin token despite `RunLevel Limited` ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). The AcctBridge design is in [Research: running commands in a second Windows account](second-windows-account-commands.md).

## Summary

1. **Why it's denied: an administrator must supply the other account's password to register an S4U task for it.** The [MS-TSCH] protocol spec has a table of what Task Scheduler checks at registration. For "Admin", "Other user", S4U, the entry is "Password required". The server returns access denied if a required password is missing or wrong. For the caller's own account it's "No password required". The check is about the password, not about a privilege: `SeTcbPrivilege`, `SeImpersonatePrivilege`, "Log on as a batch job" and the elevated token aren't what failed. Microsoft doesn't say why the rule exists.
2. **There is one documented way: give the password at registration, with the S4U logon type.** It's what the Task Scheduler UI's "Do not store password" does: it authenticates the account, then (per the archived docs) discards the password. Nothing else gets round it. Registering from SYSTEM isn't documented to be exempt. `schtasks /np` is the same S4U registration. Converting a Password task to S4U is another registration and needs the password again. An interactive-token task needs no password but runs only while the target is signed in. Group Policy Preferences exist only in domain GPOs.
3. **Tried on the Omen (2026-12-07, `fu106-1.txt` and `fu106-2.txt`): the password route works and stores nothing.** With `alice`'s password, the COM call registered `\fu106-probe` as **S4U**, and it ran with result 0. The SYSTEM account's credential folder kept the same single file, while a control registration as a Password task added one (and deleting that task removed it). Without the password, every route was denied with `0x80070005`, `schtasks /np` included; an interactive-token task for `alice` registered. See [What the Omen showed](#what-the-omen-showed-2026-12-07).
4. **Nobody but Administrators can change a task, whoever registered it.** Every task the probes registered, and both real S4U tasks on the Omen, are owned by `BA`. The task's principal gets `FR` and the registering account gets no entry of its own. So the "creator has full control" worry below doesn't hold on this build.
5. **Decision (the user, 2026-12-07): use the password route.** Registering with the target's password from an elevated admin is fine, as long as nobody has to sign in and out. `tools/syncthing-boot-task.ps1 -User <account>` now asks for that account's password, checks it before changing anything, and registers the task through the COM call with `TASK_LOGON_S4U`. For the caller's own account it registers without a password, as before. `acctbridge-setup.ps1 -Target <account>` does the same since 2026-12-07: run from the caller, elevated, it asks for the target's password and needs no sign-in. It hasn't set up a direction that way yet. **Done on the Omen (2026-12-07, `fu106-4.txt`):** from `guest`, elevated, `-User alice -Apply` re-registered `\Syncthing (save sync)` as S4U with a boot trigger, `O:BA` with only `FR` for `alice`. The SYSTEM credential folder stayed at 1 file, and Syncthing came back at Medium integrity with homelab connected.

## What Task Scheduler checks at registration

**The rule.** "When you register a task from an account that is a member of the Administrators group, then you only need to specify a password while registering the task in the following situations: … If you register the task to run under the security context of a different user's account and you use the TASK_LOGON_S4U flag" ([Security Contexts for Tasks](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks), updated 2025-05-12). The other situation is TASK_LOGON_PASSWORD, for any account.

**The protocol spec says the same, as a table.** "When adding a task to the task store, the server SHOULD check the following security permissions … and MUST return ERROR_ACCESS_DENIED if the task is not allowed" ([MS-TSCH 3.2.5.1.1 Task Registration Security Checks](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/d90eccec-83e9-450c-b144-17633c47be9a), updated 2024-10-30). The rows for an admin:

| Scheduling user | Task runs as | S4U ("credentials stored centrally with Service For User") | Password ("stored locally") | Interactive ("running as logged-on user") |
|---|---|---|---|---|
| Admin | Self | No password required | Password required | No password required |
| Admin | Other user | **Password required** | Password required | No password required |
| Admin | Group | Not allowed | Not allowed | No password required |
| Admin | System | No password required | No password required | No password required |

**Where the error comes from.** `SchRpcRegisterTask`, the server side of every registration, must "Perform security validation as specified in section 3.2.5.1.1" and "Return E_ACCESSDENIED if a password is required (section 3.2.5.1.1) but the password provided in the pCreds parameter is not valid for the principal chosen" ([MS-TSCH SchRpcRegisterTask](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/849c131a-64e4-46ef-b015-9d4c599c5167), updated 2024-10-30). No password was passed, so that's the `0x80070005`. The COM page describes the same code only as "Access is denied to connect to the Task Scheduler service" ([RegisterTaskDefinition](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/nf-taskschd-itaskfolder-registertaskdefinition), updated 2024-02-22), which is misleading here.

**What it isn't:**
- **Elevation.** `guest` was elevated. An elevated token lets an admin register Highest-run-level tasks ([Security Contexts](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks)), but the matrix rows are "Admin", and the admin row still says "Password required".
- **"Log on as a batch job" (`SeBatchLogonRight`).** It decides whether the task can *start*: S4U and Password tasks "will only launch if the specified user has the Logon as Batch privilege enabled" ([Security Contexts](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks)). A missing right gives a success code at registration, `SCHED_S_BATCH_LOGON_PROBLEM` (`0x0004131C`), "The task is registered, but may fail to start" ([RegisterTaskDefinition](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/nf-taskschd-itaskfolder-registertaskdefinition)). On a client, the effective default is Administrators ([Log on as a batch job](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/log-on-as-a-batch-job)), and `alice` is one.
- **`SeTcbPrivilege` ("Act as part of the operating system").** For a Kerberos S4U logon, the *caller of LsaLogonUser* needs it only to get an impersonation token; "Otherwise, the identity token is used" ([LsaLogonUser](https://learn.microsoft.com/en-us/windows/win32/api/ntsecapi/nf-ntsecapi-lsalogonuser), updated 2024-02-22). That caller is the Task Scheduler service, not the person registering. No account has the right by default; services get it by running as Local System ([Act as part of the operating system](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/act-as-part-of-the-operating-system)). `alice` registered its own S4U task without it. The local-account (MSV1_0) S4U structure has no Learn page that I found, so for local accounts the docs don't say more.
- **`SeImpersonatePrivilege`.** It's about the task's process: without `RequiredPrivileges`, a task gets "the default privileges of task principal account without the SeImpersonatePrivilege" ([Task Security Hardening](https://learn.microsoft.com/en-us/windows/win32/taskschd/task-security-hardening), updated 2025-03-11). Nothing ties it to registration.

**Why it's a password rule.** Microsoft doesn't say. *Inference, not documented:* S4U lets the service build a token for an account without the account's password. Without the rule, any admin could get any other account's token through a task. The trial showed what that token holds on this build: `alice`'s full admin token, which could decrypt `alice`'s DPAPI data ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). An admin who resets another account's password doesn't get that. The matrix fits this reading: an interactive-token task for another user needs no password, since it runs only inside a session that user opened themselves.

## Each way round it

| Candidate | Documented to work? | Verdict |
|---|---|---|
| Register from SYSTEM (one-shot SYSTEM task, or `psexec -s`) | No. The matrix has only "Admin" and "Non-Admin" scheduling users; the docs don't say SYSTEM is exempt | Ruled out: untested, adds a SYSTEM-run step, `psexec` is third-party |
| `schtasks /create /ru alice /np` | It's the same registration | Ruled out: expect the same denial |
| Register with Password, then convert to S4U | No | Ruled out: stores the password first, and the conversion is another registration that needs it again |
| Interactive token (`TASK_LOGON_INTERACTIVE_TOKEN`) | Yes, no password | Ruled out: runs only while the target is signed in |
| Group Policy Preferences scheduled task | No | Ruled out: domain GPOs only |
| **S4U with the target's password given at registration** | **Yes** | The only documented route. **Works on the Omen, stores nothing (2026-12-07); in use** |
| Grant `guest` more rights (`SeTcbPrivilege`) | No: the check is a password, not a privilege | Ruled out, and dangerous |

**SYSTEM.** The spec's table has rows for "Admin" and "Non-Admin" scheduling users only ([MS-TSCH 3.2.5.1.1](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/d90eccec-83e9-450c-b144-17633c47be9a)). Its "System" rows are about tasks that *run as* SYSTEM. The docs don't say what applies when SYSTEM is the caller. *Inference:* SYSTEM's token has the Administrators group, so it's likely treated as "Admin" and would need the password too. Group Policy Preferences do register tasks from SYSTEM: a user GPP task "must be applied in the default system security context" ([User GPP Scheduled Task item fails to apply](https://learn.microsoft.com/en-us/troubleshoot/windows-server/group-policy/user-gpp-scheduled-task-item-fails-apply), updated 2026-02-18). That article doesn't say which logon type those tasks get, so it doesn't settle S4U. Trying it means making a task that runs a script as SYSTEM, which is a change and needs the user's decision.

**`schtasks /np`.** "No password is stored. The task runs non-interactively as the given user. Only local resources are available" ([schtasks create](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/schtasks-create), updated 2025-10-22). That's TASK_LOGON_S4U's description ("no password is stored by the system and there is no access to either the network or to encrypted files", [TASK_LOGON_TYPE](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/ne-taskschd-task_logon_type)), but the schtasks page doesn't name the logon type. So which logon type `/np` gives is inference until the probe reads it back. It goes through the same service, so it should meet the same check.

**Password, then convert.** A Password task stores the password: "If a password is required, the server MUST update its credential store with the principal chosen and the password provided" ([SchRpcRegisterTask](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/849c131a-64e4-46ef-b015-9d4c599c5167)), and Windows keeps it with Credential Manager ([MS-TSCH product behavior note 48](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/2d1fbbab-fe6c-4ae5-bdf5-41dc526b2439)). Changing the logon type is a new `SchRpcRegisterTask` call (with TASK_UPDATE), and the docs don't exempt updates from the check. Whether the stored password is removed on conversion isn't documented. It's the direct route with extra steps and a stored password in the middle.

**Interactive token.** No password is needed for another user ([MS-TSCH 3.2.5.1.1](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/d90eccec-83e9-450c-b144-17633c47be9a)). But "User must already be logged on. The task will be run only in an existing interactive session" ([TASK_LOGON_TYPE](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/ne-taskschd-task_logon_type)). A boot task for Syncthing, or AcctBridge with the target signed out, needs S4U.

**Group Policy Preferences.** "Preference items are available only in domain-based GPOs" ([Working with Control Panel Settings Preference Items](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-r2-and-2012/dn789200%28v=ws.11%29)). The Omen isn't in a domain, so whether Home has `gpedit` doesn't matter. And since MS14-025, GPP scheduled tasks can't store credentials "to run as an arbitrary user", and "the 'Do not store password' check box is disabled" ([KB2962486](https://support.microsoft.com/help/2962486), 2014-05-13).

### The password route

This is the documented way. The archived Task Scheduler help describes the UI's checkbox: "If you select the checkbox labeled Do not store password, Task Scheduler will not store the credentials supplied on the local computer, but will discard them after properly authenticating the user. When required to run the task, the Task Scheduler service will use the 'Service-for-User' (S4U) extensions … to retrieve the user's token" ([Task Security Context](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2008-r2-and-2008/cc722152%28v=ws.11%29), archived, for Windows 7 and Server 2008 R2, page dated 2013-02-22). In the API, that's `RegisterTaskDefinition` with the target as `userId`, its password, and `TASK_LOGON_S4U` as `logonType` ([RegisterTaskDefinition](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/nf-taskschd-itaskfolder-registertaskdefinition)).

What it takes. The open points below were settled on the Omen (2026-12-07): see [What the Omen showed](#what-the-omen-showed-2026-12-07).
- **The cmdlet can't do it as written.** `Register-ScheduledTask`'s `Principal` parameter set has no `-Password`. The `User`, `Xml` and `Object` sets take `-User` and `-Password` ([Register-ScheduledTask](https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/register-scheduledtask)), but the page doesn't say which logon type results. The COM call names the logon type explicitly, so it's the one to use.
- **Is the password kept?** The spec says both. "LogonType of S4U: … The server MUST NOT save a password." And, a few steps later, "If a password is required, the server MUST update its credential store with the principal chosen and the password provided" ([SchRpcRegisterTask](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/849c131a-64e4-46ef-b015-9d4c599c5167)). The archived help says it's discarded. **On the Omen, nothing was stored** (below).
- **Who can change the task afterwards.** "By default, a user who creates a task can read, update, delete, and run the task" ([Security Contexts](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks)). With no security descriptor given, the spec says "Task creator/owner has full control on the task configuration and Administrators have read and delete permissions" ([SchRpcRegisterTask](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/849c131a-64e4-46ef-b015-9d4c599c5167)). For some calls, Windows skips the file checks for an elevated local administrator ([product behavior notes 70 and 79](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tsch/2d1fbbab-fe6c-4ae5-bdf5-41dc526b2439)), so the DACL matters for everyone else. The pages don't say whether "creator" means an ACE for the creator's own SID. If it does, a task registered by `guest` that runs with `alice`'s full admin token could have its action changed by any unelevated `guest` process. That's the silent elevation this design rules out. The registration would have to pass an explicit `sddl` (as `acctbridge-setup.ps1` sets one afterwards), then read the owner and DACL back and check that no non-admin SID has write access. **On the Omen, it doesn't:** the owner is `BA` and the creator gets no entry (below).
- **The password is typed into the caller's session.** The user types `alice`'s password into a Windows credential dialog in an elevated window running as `guest`. The user accepted this (2026-12-07): it saves signing in and out.

## A probe for the Omen

Run from `guest`, **elevated** (Windows PowerShell 5.1). It registers a throwaway task `\fu106-probe` five ways and deletes it after each try. The action is `cmd.exe /c exit 0`, and the COM and cmdlet tries have no trigger. The `schtasks` tries need a trigger, so they get Sundays at 03:00, and the task is deleted seconds later. Nothing is stored and no password is asked for. If `schtasks` asks for a password anyway, press Enter without typing one. It stops before registering anything if a task called `fu106-probe` already exists.

```powershell
& {
  $name   = 'fu106-probe'
  $self   = "$env:COMPUTERNAME\$env:USERNAME"
  $target = "$env:COMPUTERNAME\alice"
  function Show-Err($err) {
    $x = $err.Exception; $i = 0
    while ($x) {
      "  [{0}] {1} HResult=0x{2:X8}: {3}" -f $i, $x.GetType().FullName, $x.HResult, (($x.Message -replace '\s+', ' ').Trim())
      if ($x.PSObject.Properties['NativeErrorCode']) { "      NativeErrorCode=$($x.NativeErrorCode) StatusCode=$($x.StatusCode)" }
      if ($x.PSObject.Properties['ErrorCode'])       { "      ErrorCode=0x{0:X8}" -f $x.ErrorCode }
      $x = $x.InnerException; $i++
    }
  }
  function Show-Probe {
    $t = Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue
    if (-not $t) { '  task: not registered'; return }
    "  task: user=$($t.Principal.UserId) logon=$($t.Principal.LogonType) runlevel=$($t.Principal.RunLevel)"
    $s = New-Object -ComObject Schedule.Service; $s.Connect()
    '  owner+DACL: ' + $s.GetFolder('\').GetTask($name).GetSecurityDescriptor(5)
  }
  if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) { throw "a task named $name already exists: look at it before running this" }
  $elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  "caller: $self  elevated: $elevated  target: $target  build: $([Environment]::OSVersion.Version)"
  $who = Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | ForEach-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwner).User } | Sort-Object -Unique
  "signed in (explorer.exe owners): $($who -join ', ')"
  try { Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | ForEach-Object { "Administrators member: $($_.Name)" } } catch { "couldn't list Administrators: $($_.Exception.Message)" }
  'privileges (Tcb, Impersonate, AssignPrimaryToken):'
  whoami /priv | Select-String 'SeTcbPrivilege|SeImpersonatePrivilege|SeAssignPrimaryTokenPrivilege' | ForEach-Object { "  $($_.Line.Trim())" }
  'groups (Administrators, High and Medium labels):'
  whoami /groups /fo csv | ConvertFrom-Csv | Where-Object { $_.SID -in 'S-1-5-32-544', 'S-1-16-12288', 'S-1-16-8192' } | ForEach-Object { "  $($_.SID) $($_.Attributes)" }
  if (-not $elevated) { throw 'run this from an elevated PowerShell' }

  $action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c exit 0'
  $svc = New-Object -ComObject Schedule.Service; $svc.Connect(); $root = $svc.GetFolder('\')
  function New-Def([int]$logon) {
    $d = $svc.NewTask(0)
    $d.Principal.UserId = $target; $d.Principal.LogonType = $logon; $d.Principal.RunLevel = 0   # 0 = TASK_RUNLEVEL_LUA (Limited)
    $a = $d.Actions.Create(0); $a.Path = 'cmd.exe'; $a.Arguments = '/c exit 0'
    $d
  }

  "`n--- 1. Register-ScheduledTask, principal = caller, S4U, Limited (control: expect registered)"
  try {
    Register-ScheduledTask -TaskPath '\' -TaskName $name -Action $action -Principal (New-ScheduledTaskPrincipal -UserId $self -LogonType S4U -RunLevel Limited) -ErrorAction Stop | Out-Null
    '  result: registered'
  } catch { '  result: failed'; Show-Err $_ }
  Show-Probe
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 2. Register-ScheduledTask, principal = alice, S4U, Limited (the failing call: expect access denied)"
  try {
    Register-ScheduledTask -TaskPath '\' -TaskName $name -Action $action -Principal (New-ScheduledTaskPrincipal -UserId $target -LogonType S4U -RunLevel Limited) -ErrorAction Stop | Out-Null
    '  result: registered'
  } catch { '  result: failed'; Show-Err $_ }
  Show-Probe
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 3. COM RegisterTaskDefinition, principal = alice, TASK_LOGON_S4U, no password (expect access denied)"
  try { $root.RegisterTaskDefinition($name, (New-Def 2), 2, $null, $null, 2) | Out-Null; '  result: registered' } catch { '  result: failed'; Show-Err $_ }
  Show-Probe
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 4. COM RegisterTaskDefinition, principal = alice, TASK_LOGON_INTERACTIVE_TOKEN, no password (matrix says allowed)"
  try { $root.RegisterTaskDefinition($name, (New-Def 3), 2, $null, $null, 3) | Out-Null; '  result: registered' } catch { '  result: failed'; Show-Err $_ }
  Show-Probe
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 5a. schtasks /create /ru <caller> /np (control: which logon type /np gives)"
  $o = & schtasks.exe /create /tn $name /tr 'cmd.exe /c exit 0' /sc WEEKLY /d SUN /st 03:00 /ru $self /np /rl LIMITED /f 2>&1
  "  exit=$LASTEXITCODE"; $o | ForEach-Object { "  $_" }
  Show-Probe
  & schtasks.exe /delete /tn $name /f 2>&1 | Out-Null
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 5b. schtasks /create /ru alice /np (expect access denied)"
  $o = & schtasks.exe /create /tn $name /tr 'cmd.exe /c exit 0' /sc WEEKLY /d SUN /st 03:00 /ru $target /np /rl LIMITED /f 2>&1
  "  exit=$LASTEXITCODE"; $o | ForEach-Object { "  $_" }
  Show-Probe
  & schtasks.exe /delete /tn $name /f 2>&1 | Out-Null
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 6. The real S4U tasks: owner+DACL (read-only)"
  foreach ($p in '\Syncthing (save sync)', '\AcctBridge\as-alice') {
    try { $f = Split-Path $p -Parent; $n = Split-Path $p -Leaf
          "  ${p}: " + $svc.GetFolder($f).GetTask($n).GetSecurityDescriptor(5) } catch { "  ${p}: $($_.Exception.Message)" }
  }
  "  SIDs: guest=$(([Security.Principal.NTAccount]'guest').Translate([Security.Principal.SecurityIdentifier]).Value) alice=$(([Security.Principal.NTAccount]'alice').Translate([Security.Principal.SecurityIdentifier]).Value)"

  "`n--- left over"
  "  tasks named $name left (must be 0): " + @(Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue).Count
} 2>&1 | Tee-Object 'C:\Users\Public\Documents\fu106-1.txt'
```

**Reading it:**
- **1 registered, 2 and 3 denied with `0x80070005`, 4 registered:** the matrix holds on Home build 26300. The denial is the password rule, not a block on other-account tasks in general. If 4 is denied too, something stricter than the documented matrix applies.
- **1's `owner+DACL`** is the default security descriptor for a task the caller registers for itself. An ACE for `guest`'s SID (`S-1-5-21-…`) with `FA` or write access, or `O:` set to that SID rather than `BA`, means the creator can change the task without elevation. That matters for the existing tasks: see Open questions. 4's line shows the same for a task registered for another account.
- **5a's `logon=`** says what `/np` maps to (expect `S4U`). 5b should fail like 2.
- **6** reads the same for the Omen's two real S4U tasks, which run with `alice`'s full admin token. `O:` set to `alice`'s SID, or an `alice` ACE with more than `FR`/`FRFX`, means an unelevated `alice` process could change the task.
- **The privilege lines** should show no `SeTcbPrivilege` for `guest`. That's normal, and it's why the check isn't a privilege.
- **The last line** must read `0`. If it doesn't, remove the task elevated: `Unregister-ScheduledTask -TaskName 'fu106-probe' -Confirm:$false`.

## What the Omen showed (2026-12-07)

Probe 1 above (`C:\Users\Public\Documents\fu106-1.txt`) and the password probe below (`fu106-2.txt`), both from `guest` elevated, with only `guest` signed in. `guest` (`…-1002`) has `SeImpersonatePrivilege` and no `SeTcbPrivilege`. `alice` is `…-1001`. No `fu106-probe` task was left after either block.

| Try | Result | Logon type read back | Owner and DACL (beyond the inherited `BA`/`SY` entries) |
|---|---|---|---|
| 1. cmdlet, own account, S4U | registered | S4U | `O:BA`, `FR` for `guest` (the principal) |
| 2. cmdlet, `alice`, S4U, no password | **Access is denied** (CIM) | — | — |
| 3. COM, `alice`, S4U, no password | **`0x80070005` E_ACCESSDENIED** | — | — |
| 4. COM, `alice`, interactive token | registered | Interactive | `O:BA`, `FR` for `alice` only |
| 5a. `schtasks /ru guest /np` | registered (it still prompts for a password; Enter on an empty line) | S4U | `O:BA`, `FR` for `guest` |
| 5b. `schtasks /ru alice /np` | **ERROR: Access is denied** | — | — |
| 7. COM, `alice`, S4U, **with `alice`'s password** | registered; a run gave result 0 | S4U | `O:BA`, `FR` for `alice` only |
| 8. control: COM, `alice`, Password logon | registered | Password | `O:BA`, `FR` for `alice` only |

- **The matrix holds on Home build 26300**, and `/np` is S4U.
- **The registering account gets no entry,** so the "creator has full control" sentence doesn't hold here. Only the principal gets `FR`. Step 6 read the real tasks the same way: `\Syncthing (save sync)` is `O:BA` with `FR` for `alice`; `\AcctBridge\as-alice` is `O:BA` with `FR` for `alice` and `FRFX` for `guest`. No non-admin can change either.
- **The password isn't stored with S4U.** The SYSTEM account's `…\systemprofile\AppData\Local\Microsoft\Credentials` held 1 file before and after step 7. Step 8 added a file (`560` bytes), and it was gone once that task was deleted. So the folder does show a stored task password, and step 7 stored none.

The password probe. Run it from `guest`, elevated. A Windows dialog asks for `alice`'s password once. The block never prints it.

```powershell
& {
  $name   = 'fu106-probe'
  $target = "$env:COMPUTERNAME\alice"
  if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) { throw "a task named $name already exists: look at it first" }
  $credDirs = 'C:\Windows\System32\config\systemprofile\AppData\Local\Microsoft\Credentials', 'C:\Windows\System32\config\systemprofile\AppData\Roaming\Microsoft\Credentials'
  function Get-CredFiles { foreach ($d in $credDirs) { Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName)  $($_.Length)  $($_.LastWriteTime.ToString('s'))" } } }
  function Show-Probe {
    $t = Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue
    if (-not $t) { '  task: not registered'; return }
    "  task: user=$($t.Principal.UserId) logon=$($t.Principal.LogonType) runlevel=$($t.Principal.RunLevel)"
    '  owner+DACL: ' + $svc.GetFolder('\').GetTask($name).GetSecurityDescriptor(5)
  }
  function Show-CredDiff($before) {
    $after = @(Get-CredFiles); "  SYSTEM credential files: $($before.Count) before, $($after.Count) after"
    Compare-Object $before $after | ForEach-Object { "  $($_.SideIndicator) $($_.InputObject)" }
  }
  $svc = New-Object -ComObject Schedule.Service; $svc.Connect(); $root = $svc.GetFolder('\')
  function New-Def([int]$logon) {
    $d = $svc.NewTask(0); $d.Principal.LogonType = $logon; $d.Principal.RunLevel = 0
    $a = $d.Actions.Create(0); $a.Path = 'cmd.exe'; $a.Arguments = '/c exit 0'; $d
  }
  $cred = Get-Credential -UserName $target -Message "alice's password, to register the throwaway task fu106-probe"
  if (-not $cred) { throw 'no password given' }
  $pw = $cred.GetNetworkCredential().Password

  "--- 7. COM, principal = alice, TASK_LOGON_S4U, WITH alice's password"
  $b = @(Get-CredFiles)
  try { $root.RegisterTaskDefinition($name, (New-Def 2), 2, $target, $pw, 2) | Out-Null; '  result: registered' } catch { '  result: failed: 0x{0:X8} {1}' -f $_.Exception.HResult, $_.Exception.Message }
  Show-Probe
  if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) {
    Start-ScheduledTask -TaskName $name; Start-Sleep 5
    Get-ScheduledTaskInfo -TaskName $name | ForEach-Object { "  ran: lastrun=$($_.LastRunTime.ToString('s')) result=0x$('{0:X8}' -f $_.LastTaskResult)" }
  }
  Show-CredDiff $b
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue

  "`n--- 8. control: COM, principal = alice, TASK_LOGON_PASSWORD (stores the password), then deleted"
  $b = @(Get-CredFiles)
  try { $root.RegisterTaskDefinition($name, (New-Def 1), 2, $target, $pw, 1) | Out-Null; '  result: registered' } catch { '  result: failed: 0x{0:X8} {1}' -f $_.Exception.HResult, $_.Exception.Message }
  Show-Probe
  Show-CredDiff $b
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
  $pw = $null; $cred = $null
  Start-Sleep 2
  "  after deleting the control task: $(@(Get-CredFiles).Count) SYSTEM credential files"

  "`n--- left over"
  "  tasks named $name left (must be 0): " + @(Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue).Count
} 2>&1 | Tee-Object 'C:\Users\Public\Documents\fu106-2.txt'
```

## Open questions and Unverified

- **Whether the credential-folder check would catch every way of storing a password.** It caught the Password task's. LSA secrets weren't looked at.
- **The Surface (Pro) wasn't probed.** The spec's matrix doesn't distinguish editions, so it's expected to behave the same.
- **Whether SYSTEM is exempt from the password rule.** The docs don't say. Inference says no. Testing it needs a SYSTEM-run step, which is the user's decision.
- **Why the rule exists.** Microsoft doesn't say. The reason given above is inference.
