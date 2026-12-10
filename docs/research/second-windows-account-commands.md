# Research: running commands in a second Windows account

```
Question:   How can a Claude Code session running unelevated in one local Windows account run commands
            as a second local account on the same laptop, and read that account's output, without
            signing in and out each time? Pick one approach and a runner-up, and propose a small trial.
Researched: 2026-12-06, from Microsoft Learn (Task Scheduler API and cmdlets, runas, Start-Process,
            CreateProcessWithLogonW, UAC, OpenSSH for Windows, PowerShell remoting and JEA, DPAPI,
            icacls, schtasks, sudo), a Microsoft Support KB, PowerShell/Win32-OpenSSH issues, and
            Git Credential Manager's docs. No host access.
Fits:       both laptops' Windows (the Surface on Pro, the Omen on Home), either account running
            steps as the other, one scheduled task per direction
```

On the Surface ([host page](../hosts/surface.md)), Claude runs as `alice`. Dev work is in `ShreyasJenner`. Both are local Administrators that run unelevated under UAC, and the built-in `Administrator` is in the group too. `alice`'s unelevated shell gets "Access is denied" on `C:\Users\ShreyasJenner`, so in the Gitea SSH session every step for `ShreyasJenner` meant a switch: sign in, paste the block into a text file in `C:\Users\Public\Documents`, copy the output there, and switch back. Files have gone from `alice` to `ShreyasJenner` through `C:\Users\Public\ludusavi-handoff` before, and a second account can't read `alice`'s Syncthing config ([incident](../incidents/2026-12-04-removegame-syncthing-config-access-denied.md)). One precedent matters here: the task `\Syncthing (save sync)` already runs at startup as `alice` with the S4U logon type and no stored password ([Syncthing § Two accounts on a laptop](../services/syncthing.md#two-accounts-on-a-laptop)). Tailscale runs unattended and is owned by `alice` ([Tailscale](../services/tailscale.md)). Sunshine streams whichever account holds the console, so nothing here may take the console or sign anyone out ([Sunshine § Accounts and sign-in](../services/sunshine.md#accounts-and-sign-in)). The HP Omen (`desktop-pc`) has no host page. It was probed on 2026-12-06 from `guest`, unelevated. It runs **Windows 11 Home Single Language**, not Pro. `guest`'s token is Medium Mandatory Level with Administrators "deny only", so it's a UAC-filtered admin. No `sshd` is installed, `ssh-agent` is Disabled, and WinRM is Stopped (Manual). `C:\Users\Public\Documents` gives Administrators, SYSTEM and CREATOR OWNER Full control, and INTERACTIVE, SERVICE and BATCH Modify. There, Claude runs as `guest`, and the other account is `alice`.

## Summary

1. **Recommended: one on-demand scheduled task per direction, registered as the target account with the S4U logon type ("run whether user is logged on or not", no password stored), RunLevel Limited, and a task ACL that lets the calling account run it.**
   - Claude writes the step to a handoff folder that only the caller can write. It then runs `schtasks /run`, waits for a done marker, and reads the output from a folder that only the target can write.
   - Per step, the user does one thing: approve Claude's tool call. Nothing is stored that's secret, nothing listens, and nothing needs elevation per use. Setup is one elevated block per direction, run once from the target account, or from the caller with the target's password (`-Target`, since 2026-12-07).
   - The task runs in a non-interactive desktop, so the console and Sunshine aren't touched. It runs with the target's filtered (unelevated) token.
   - The catch is S4U itself: Microsoft says it has "no access to either the network or to encrypted files". TCP works (the Syncthing task proves that), and so do plain key files in `~\.ssh`. Windows credentials, DPAPI-protected data, Credential Manager and so Git Credential Manager probably don't. That's Unverified until the trial.
   - **Trial on the Omen (2026-12-06): it works, with one correction.** An S4U task for an admin account gets the account's *full* admin token, whatever its RunLevel ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). So the runner now starts each step with a reduced token, Medium integrity with Administrators deny-only. With that token, HKCU, the profile and `.ssh` work, and DPAPI doesn't. See [Trial results](#trial-results-the-omen-2026-12-06). The tools are `tools/acctbridge-setup.ps1`, `acctbridge-runner.ps1` and `acctbridge-run.ps1`.
2. **Runner-up: `Start-Process -Credential` from a small visible PowerShell window that Claude opens, where the user types the target's password for each step.** No setup, no stored secret and no listener. It's a full logon with a password, so DPAPI, Credential Manager and GCM should work (Unverified). It costs a second action per step, typing the password. It's also the fallback for steps the S4U task can't do, and for the Omen if S4U fails on Home.
3. **Variants of the pick:** the same task with a **stored password** (logon type Password) gives network credentials and DPAPI, but the target's password is kept by Task Scheduler. With **"run only when user is logged on"** (interactive token) there's no password, but the task runs only while the target is signed in.
4. **Not recommended:**
   - **OpenSSH Server on loopback.** An admin account's SSH session is always elevated, "by design", so an unelevated caller holding the key would get a silent elevated shell. Keys for admin accounts all go in one shared `administrators_authorized_keys` file. A private key sits on disk, a service listens, and GCM's credential store doesn't work over SSH.
   - **PowerShell remoting to localhost.** A loopback connection needs "Run as administrator" on every use, and `Enable-PSRemoting` listens on every address.
   - **JEA.** It runs commands as a virtual admin account or a gMSA, never as the target user, so it has no profile.
   - **`runas`.** It asks for the password on the console, which Claude's tool doesn't have. `/savecred` would let any process of the caller run anything as the target without a prompt, and `/netonly` doesn't change the local identity.
   - **A handoff folder alone** runs nothing. It's a part of 1 and 2, not a way in.
   - **`sudo` for Windows** "does not support running programs as other users" ([Sudo for Windows](https://learn.microsoft.com/en-us/windows/advanced-settings/sudo/), page updated 2026-02-26).

## Comparison

"Caller" is the account Claude runs in (`alice` on the Surface, `guest` on the Omen). "Target" is the other one.

| | User actions per step | Secrets stored | Elevation: setup / per use | Listening | Token as target | Profile state (HKCU, `.ssh`, GCM) | Home edition | Undo |
|---|---|---|---|---|---|---|---|---|
| **A. Task, S4U, on demand** (recommended) | 1: approve the tool call | None | Once per direction / none | Nothing | Filtered (RunLevel Limited), non-interactive desktop; Medium integrity Unverified | HKCU loading Unverified; key files in `.ssh` readable and TCP works; no network credentials; DPAPI, Credential Manager and GCM likely fail (Unverified) | No edition limit documented; Unverified until the Omen trial | Unregister the task, delete the folder |
| **B. `Start-Process -Credential`, password typed** (runner-up) | 2: approve, then type the password | None | None / none | Nothing | Filtered expected (Unverified) | `-LoadUserProfile` loads HKCU; password logon, so DPAPI and GCM expected to work (Unverified) | Needs the Secondary Logon service; on Home Unverified | Delete the helper script |
| **C. Task, stored password** | 1 | Target's password, kept by Task Scheduler | Once / none | Nothing | Filtered | Full logon; DPAPI and GCM expected to work (Unverified) | Unverified | As A |
| **D. Task, interactive token** | 1, only while the target is signed in | None | Once / none | Nothing | Filtered, in the target's own session | As a normal sign-in | Unverified | As A |
| **E. `runas`** | 2+: the user types the password in a console | None; with `/savecred`, a reusable credential in the caller's Credential Manager | None / none | Nothing | Filtered expected (Unverified) | `/profile` is the default | `/savecred` was "not available" on Vista Home; Windows 11 Home Unverified | Delete the saved credential |
| **F. OpenSSH Server, `ListenAddress 127.0.0.1`** | 1 | A private key in the caller's profile | Install and config / none | `sshd` on 127.0.0.1:22 | **Elevated** for admin accounts | Profile loads (Unverified); no outbound credentials, so GCM's store fails | Install on Home Unverified | Remove the capability and the firewall rule |
| **G. PowerShell remoting to localhost** | 2+ (elevated shell each time) | A credential, unless typed each time | `Enable-PSRemoting` / **every loopback use** | WinRM on every address | Depends on LocalAccountTokenFilterPolicy | Remote session; GCM likely fails (Unverified) | WinRM is present on the Omen (Stopped) | `Disable-PSRemoting`, stop WinRM |
| **H. JEA** | 1 | None | Register endpoint / every loopback use | WinRM | A virtual admin account, not the target | None of the target's | JEA preinstalled on Windows 10 1607+ | Unregister the endpoint |
| **I. Handoff folder alone** | Sign in and out | None | Once / none | Nothing | n/a | n/a | Same | Delete the folder |

## How the recommended setup works

### The pieces (per laptop, per direction)

For the Omen's direction `guest` → `alice`:

- **A folder** `C:\ProgramData\AcctBridge\as-alice\` with inheritance removed and an explicit ACL:
  - SYSTEM and Administrators: Full control. The task is registered from an elevated shell, so `runner.ps1` belongs to Administrators.
  - Caller and target: Read & execute on the whole tree. That includes `runner.ps1`, which neither can change.
  - `in\`: the caller has Modify. Claude writes `step.ps1` there.
  - `out\`: the target has Modify. The task writes `step.txt` and `done.txt` there.
  - `icacls` takes SIDs as `*S-1-…`, and the `(OI)(CI)` flags make files and subfolders inherit an entry ([icacls](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/icacls)). `/inheritance:r` with `/grant` is the form Microsoft uses to lock down `administrators_authorized_keys` ([OpenSSH key management](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_keymanagement)).
- **A fixed runner script**, `runner.ps1`, owned by Administrators. It clears `out\`, runs `in\step.ps1` with all output streams going to `out\step.txt`, and writes `out\done.txt` with the status and end time.
- **A task** `\AcctBridge\as-alice`:
  - The action is `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File …\runner.ps1`.
  - The principal is `alice` with logon type `S4U` and RunLevel `Limited` ([New-ScheduledTaskPrincipal](https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/new-scheduledtaskprincipal)).
  - It has no trigger, a 30-minute time limit, and `MultipleInstances IgnoreNew`.
- **A task ACL** that gives the caller read and execute on the task.

One step then goes like this. Claude writes `in\step.ps1` and runs `schtasks /run /tn '\AcctBridge\as-alice'`, which "starts a scheduled task immediately" using "the … user account … saved in the task" ([schtasks run](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/schtasks-run)). It polls until `done.txt` is newer than the start, then prints `step.txt`. The user sees the whole step in the tool-call approval and approves it once.

### Why each part is shaped this way

- **The target registers its own task.** Microsoft's wording is that an administrator needs to "specify a password" when registering a task "under the security context of a different user's account" with S4U, but not for their own account ([Security Contexts for Tasks](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks), updated 2025-05-12). So setup is done signed in as the target, elevated, and no password is typed or stored. That's one sign-in per direction, once. *Since 2026-12-07 (follow-up 106), `acctbridge-setup.ps1 -Target` can instead be run from the caller with the target's password, which is checked and not stored.*
- **The task ACL.** "A user who creates a task can read, update, delete, and run the task", and members of Administrators can run any task. Running needs "file execute permission on a task", and this default changes "when the DACL of the task file is changed" (same page). The caller's unelevated token has Administrators only as "deny only", so it needs its own entry. `RegisteredTask.SetSecurityDescriptor` sets the ACL ([docs](https://learn.microsoft.com/en-us/windows/win32/taskschd/registeredtask-setsecuritydescriptor)). By default, Task Scheduler also adds an allow entry for the task's principal, unless `TASK_DONT_ADD_PRINCIPAL_ACE` is passed ([RegisterTaskDefinition](https://learn.microsoft.com/en-us/windows/win32/taskschd/taskfolder-registertaskdefinition)). The trial gives the caller `FRFX` (generic file read and execute). Unverified: that this is exactly what Task Scheduler checks for run and for status queries. The trial prints the resulting ACL.
- **RunLevel Limited.** "By default, a task runs with low level privileges when UAC is turned on", and `TASK_RUNLEVEL_HIGHEST` is what elevates (same page). With Limited, the caller gets the target's unelevated rights, not a quiet way around UAC. Steps that need admin rights still go to the user in an elevated window, as today.
  - **Wrong for S4U (trial, 2026-12-06):** the task got `alice`'s full admin token, High integrity with Administrators enabled ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). An S4U logon isn't split by UAC, and Limited didn't filter it. The unelevated token now comes from the runner, not from the task.
- **S4U.** "The service will log the user on using Service For User (S4U), and the task will run in a non-interactive desktop. When an S4U logon is used, no password is stored by the system and there is no access to either the network or to encrypted files" ([TASK_LOGON_TYPE](https://learn.microsoft.com/en-us/windows/win32/api/taskschd/ne-taskschd-task_logon_type), updated 2024-02-22).
  - "Non-interactive desktop" is why it can't take the console. It also means a step can't show a window or wait for input.
  - "No access to the network" means no Windows network credentials, not no TCP. The S4U Syncthing task on the Surface connects to homelab over the tailnet (verified 2026-11-26, [Syncthing](../services/syncthing.md#two-accounts-on-a-laptop)). So `ssh` with an unencrypted key file in `~\.ssh` (the `gitea` alias) should work. Unverified until the trial runs `ssh -T gitea`.
  - "Encrypted files" covers EFS. DPAPI decrypts with "logon credentials that match those of the user who encrypted the data" ([CryptProtectData](https://learn.microsoft.com/en-us/windows/win32/api/dpapi/nf-dpapi-cryptprotectdata)), and an S4U logon has no password. Microsoft's 2021 fix "Addresses an issue in which using local Service for User (S4U) affects Data Protection API (DPAPI) credential keys" ([KB4598291](https://support.microsoft.com/help/4598291), 2021-02-02), which shows the two interact. Whether DPAPI, and so Credential Manager, works inside an S4U task is **Unverified**. The trial decrypts a test blob made in the target's own session.
  - Batch logon right: S4U and Password tasks "will only launch if the specified user has the Logon as Batch privilege enabled. Administrators and Backup Operators group users have this privilege enabled by default" ([Security Contexts](https://learn.microsoft.com/en-us/windows/win32/taskschd/security-contexts-for-running-tasks)). The two user accounts on each laptop are admins today. If one is ever made a standard user, its task stops launching.
- **Git Credential Manager.** Its default store on Windows is Credential Manager, which "Does not work over a network/SSH session" ([GCM credential stores](https://github.com/git-ecosystem/git-credential-manager/blob/main/docs/credstores.md), read 2026-12-06). Its other Windows store is DPAPI-protected files. Both depend on DPAPI working. The Playbook's repos push over SSH to Gitea ([Gitea § SSH and clone URLs](../services/gitea.md#ssh-and-clone-urls)), so GCM matters only for HTTPS remotes. A step that needs GCM goes to the runner-up, or to variant C.
- **HKCU and the profile.** Whether Task Scheduler loads the target's registry hive for an S4U task isn't stated in the pages read. It's **Unverified**, and the trial reads `HKCU:` and `$env:USERPROFILE`.

### What it changes for security

- **What the caller gains:** any process running as the caller, Claude included, can run anything as the target, unelevated, whenever the task is enabled. That's the point. The approval prompt is the only gate. Today the same caller could already reach the target's files by elevating, with a UAC prompt.
- **What nobody gains:** elevation. No other account can write `in\` or `runner.ps1`, and no other account can run the task.
- **Output filtering:** the target's output lands where the caller can read it. The Playbook's rule that `.env`, `app.ini` and the like are only ever shown filtered applies to every step as usual.
- **Why not Public Documents:** it would work as the handoff folder, since INTERACTIVE and BATCH have Modify there. But then any signed-in account or any batch job could change a staged `step.ps1` before it runs as the target. A dedicated folder costs one `icacls` line.

### Both directions, both laptops

Each direction is its own task and folder. On the Surface that's `as-ShreyasJenner` (caller `alice`) and, if wanted, `as-alice` (caller `ShreyasJenner`). On the Omen it's `as-alice` (caller `guest`) and `as-guest` (caller `alice`). Each is set up once, elevated, from its target account (or, since 2026-12-07, from the caller with `-Target` and the target's password). The Omen runs Home. Nothing in the Task Scheduler documentation limits S4U by edition, but no S4U task has run there yet. That's why the trial starts there.

**The Surface's code page:** its system locale is `ja-JP`, and PowerShell 5.1 reads BOM-less UTF-8 as code page 932 ([Surface § System settings](../hosts/surface.md#system-settings)). Keep `step.ps1` ASCII, or write it with a BOM (`Set-Content -Encoding UTF8` in 5.1 writes one).

## The runner-up: `Start-Process -Credential`, password typed per step

- **How:** `Start-Process -Credential` takes a PSCredential. "If you type a user name, you're prompted to enter the password". `-LoadUserProfile` loads the profile "stored in the `HKEY_USERS` registry key" ([Start-Process, 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/start-process?view=powershell-5.1)). Underneath, the target is logged on from its "clear-text password" ([CreateProcessWithLogonW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-createprocesswithlogonw)), so the target has real credentials. DPAPI, Credential Manager and GCM should therefore work (Unverified).
- **The prompt can't be in Claude's own shell.** Claude's PowerShell tool runs `-NonInteractive` with no console input. So Claude starts a separate visible window (`Start-Process powershell.exe -ArgumentList '-File C:\ProgramData\AcctBridge\prompt-as-<target>.ps1'`). That window runs `Get-Credential` for the target, then `Start-Process powershell.exe -Credential $c -LoadUserProfile -Wait -WindowStyle Hidden` on the same `runner.ps1`. The password exists only in that window's memory, as a SecureString, and the output goes to the same `out\` folder.
- **Working directory:** the new process "accesses the specified directory and executable image in the security context of the target user" (same page). It must start in a folder the target can read, such as `C:\ProgramData\AcctBridge\…`, not the caller's profile.
- **Needs:** the Secondary Logon service ("If the **runas** command fails, the **Secondary Logon** service might not be running", [runas](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-R2-and-2012/cc771525(v=ws.11))). Trial step 1 reads its state on the Omen.
- **Token:** under UAC, a local admin logged on this way is expected to get the filtered token (Unverified; the trial would show it with `whoami /groups`).
- **Saving the password** with `Export-Clixml` would cut it to one action per step. Microsoft says the file can be decrypted by "only your user account on only that computer" ([Export-Clixml](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/export-clixml?view=powershell-5.1)). But "your user account" is the caller, so every process of the caller, Claude included, could recover the target's password. Not recommended.
- **Where it beats the pick:** steps that need the target's Windows credentials: GCM, Credential Manager, anything DPAPI-protected, SMB. It's also the fallback if S4U doesn't run on Home.

## Why not the others

**`runas`.**
- It prompts for the password on the console ("Enter the user's password only when prompted"), and Claude's tool has none ([runas](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-R2-and-2012/cc771525(v=ws.11)); this is the current Learn copy, written for Windows 8 and Server 2012).
- `/savecred` uses "credentials … previously saved by this user". Once saved, any later `runas /savecred /user:<target>` from any process of the caller runs any program as the target without a prompt. The same page says it was "not available" on Vista Home and Starter. On Windows 11 Home it's Unverified.
- `/netonly` "is for remote access only". The underlying flag says "The new process uses the same token as the caller" ([CreateProcessWithLogonW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-createprocesswithlogonw)), so the local identity stays the caller's.
- Without `/savecred` it does what the runner-up does, less conveniently.

**OpenSSH Server on loopback.**
- **Setup:** an elevated install of the `OpenSSH.Server~~~~0.0.1.0` capability. The install "creates and enables a firewall rule named `OpenSSH-Server-In-TCP`" for port 22 ([Get started](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse), updated 2026-09-08). That rule would have to be removed, and `ListenAddress 127.0.0.1` set ([sshd_config(5)](https://man.openbsd.org/sshd_config#ListenAddress)).
- **Home:** the prerequisites name a version (Windows 10 build 1809) and not an edition, so Home is Unverified. `Get-WindowsCapability` needs elevation on the Omen.
- **Keys:** for a member of Administrators, "`%programdata%/ssh/administrators_authorized_keys` is used instead" of the user's own file ([server configuration](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh-server-configuration), updated 2025-08-05). Both accounts on each laptop are admins, so one shared file would hold the keys for both. Whether a `Match User` block can give each account its own file is Unverified.
- **Token:** the session is elevated. A maintainer: "For admin users, ssh connection is an elevated session … This is by design" ([#1652](https://github.com/PowerShell/Win32-OpenSSH/issues/1652), 2020-09-02), and "All admin user network connections are elevated" ([#1713](https://github.com/PowerShell/Win32-OpenSSH/issues/1713), 2020-12-09). Unelevated Claude with the key would get a full admin shell with no UAC prompt.
- **Secrets:** the caller's private key "is the equivalent of a password" ([key management](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_keymanagement)).
- **Credentials:** "A remote session opened via key-based authentication doesn't have associated user credentials" (same page), so GCM's Credential Manager store fails too ([GCM](https://github.com/git-ecosystem/git-credential-manager/blob/main/docs/credstores.md)).
- **Verdict:** more to install, a listener, a stored key, and elevation the caller shouldn't have.

**PowerShell remoting (WinRM) to localhost.**
- **Elevation per use:** "Administrator privileges are required for … Establishing a remote connection to the local computer. This is commonly known as a 'loopback' scenario" ([about_Remote_Requirements](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_remote_requirements?view=powershell-5.1), updated 2025-11-07). That alone rules it out.
- **Listener:** `Enable-PSRemoting` "Creates a listener to accept requests on any IP address" and a firewall exception. On client Windows with a Public network, it needs `-SkipNetworkProfileCheck`, which opens the local subnet ([Enable-PSRemoting](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/enable-psremoting?view=powershell-5.1)).
- **Access:** the default session configurations "only allow access to members of the Administrators group".
- **Token:** a local admin connecting over the network gets a filtered token, unless `LocalAccountTokenFilterPolicy` is `1` ("This value builds an elevated token", [UAC remote restrictions](https://learn.microsoft.com/en-us/troubleshoot/windows-server/windows-security/user-account-control-and-remote-restriction), updated 2026-02-19). That's a machine-wide change, which weakens every network logon of a local admin.
- **Home:** WinRM exists on the Omen (Stopped, Manual, 2026-12-06 probe).

**JEA.**
- **Identity:** JEA runs commands as a "Local Virtual Account", which on a workstation belongs to the local Administrators group, or as a group-managed service account, "only available on domain-joined machines" ([session configurations](https://learn.microsoft.com/en-us/powershell/scripting/security/remoting/jea/session-configurations)). It never runs as the target user, so there's no profile, `.ssh` or GCM.
- **Remoting:** it sits on PowerShell remoting ([prerequisites](https://learn.microsoft.com/en-us/powershell/scripting/security/remoting/jea/prerequisites)), so it inherits the loopback elevation rule above.

**A handoff folder by itself** is what's done today. It needs the sign-in and sign-out. It survives as the `in\` and `out\` folders above.

## Proposed trial

**Ran on the Omen on 2026-12-06; see [Trial results](#trial-results-the-omen-2026-12-06).** The runner in step 2 below ran steps with the target's full admin token. Don't use it. Set up a direction with `tools/acctbridge-setup.ps1` instead. The blocks are kept as the record of what was run.

On the Omen first, because it's Home and Claude runs there now: `guest` (caller) → `alice` (target). Then the Surface. Each block is PowerShell 5.1. Steps 1, 3 and 4 run in Claude's shell as `guest`, unelevated. Step 2 needs one sign-in to `alice`.

**Step 1. Check (read-only, `guest`, unelevated).** It confirms nothing named AcctBridge exists, which is why no backup is needed. It also gets the two SIDs (not secrets) and the state of the services involved.

```powershell
& {
  (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
  Get-LocalUser -Name alice, guest | Select-Object Name, Enabled, SID
  "AcctBridge folder exists: $(Test-Path 'C:\ProgramData\AcctBridge')"
  Get-ScheduledTask -TaskPath '\AcctBridge\' -ErrorAction SilentlyContinue | Select-Object TaskName, State
  Get-Service -Name Schedule, seclogon | Select-Object Name, Status, StartType
} 2>&1 | Tee-Object "$HOME\acctbridge-1.txt"
```

**Step 2. Set up (change; sign in as `alice`, PowerShell elevated, once).** It creates the folder and its ACL, the runner, a DPAPI test blob made in `alice`'s own session (it holds only the text `acctbridge-dpapi-test`), the task, and the task ACL. It prints the task's DACL and the folder ACLs at the end. Then switch back to `guest` without signing `alice` out.

```powershell
& {
  $ErrorActionPreference = 'Stop'
  $target = 'alice'; $caller = 'guest'
  $tSid = (Get-LocalUser -Name $target).SID.Value
  $cSid = (Get-LocalUser -Name $caller).SID.Value
  $root = 'C:\ProgramData\AcctBridge'
  $base = "$root\as-$target"
  New-Item -ItemType Directory -Force -Path "$base\in", "$base\out" | Out-Null
  icacls $root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' "*${tSid}:(OI)(CI)RX" "*${cSid}:(OI)(CI)RX"
  icacls "$base\in" /grant "*${cSid}:(OI)(CI)M"
  icacls "$base\out" /grant "*${tSid}:(OI)(CI)M"
  $runner = @'
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$out = Join-Path $base 'out'
Get-ChildItem -LiteralPath $out -File | Remove-Item -Force
$log = Join-Path $out 'step.txt'
$status = 'ok'
try { & (Join-Path $base 'in\step.ps1') *>&1 | Out-File -FilePath $log -Encoding utf8 -Width 300 }
catch { $_ | Out-File -FilePath $log -Encoding utf8 -Append; $status = 'error' }
"status=$status end=$((Get-Date).ToString('s'))" | Out-File -FilePath (Join-Path $out 'done.txt') -Encoding ascii
'@
  Set-Content -LiteralPath "$base\runner.ps1" -Value $runner -Encoding Ascii
  Add-Type -AssemblyName System.Security
  $blob = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::ASCII.GetBytes('acctbridge-dpapi-test'), $null, 'CurrentUser')
  [IO.File]::WriteAllBytes("$base\dpapi-test.bin", $blob)
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$base\runner.ps1`"" -WorkingDirectory $base
  $principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\$target" -LogonType S4U -RunLevel Limited
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskPath '\AcctBridge\' -TaskName "as-$target" -Action $action -Principal $principal -Settings $settings -Description "Runs $base\in\step.ps1 as $target; $caller may run it" | Out-Null
  $svc = New-Object -ComObject Schedule.Service
  $svc.Connect()
  $task = $svc.GetFolder('\AcctBridge').GetTask("as-$target")
  $task.SetSecurityDescriptor("D:(A;;FA;;;SY)(A;;FA;;;BA)(A;;FRFX;;;$cSid)", 0)
  "Task DACL: $($task.GetSecurityDescriptor(4))"
  icacls $root /t
} 2>&1 | Tee-Object "$HOME\acctbridge-2.txt"
```

Undo (elevated, from any admin account):

```powershell
& { Unregister-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-alice' -Confirm:$false; $s = New-Object -ComObject Schedule.Service; $s.Connect(); $s.GetFolder('\').DeleteFolder('AcctBridge', 0); Remove-Item -LiteralPath 'C:\ProgramData\AcctBridge' -Recurse -Force } 2>&1 | Tee-Object "$HOME\acctbridge-undo.txt"
```

**Step 3. Run a probe as `alice` (Claude, as `guest`, unelevated).** Every later step looks like this, with a different `$step`. The probe prints only identities, yes/no answers and counts.

```powershell
& {
  $base = 'C:\ProgramData\AcctBridge\as-alice'
  $step = @'
"whoami: $(whoami)"
whoami /groups | Select-String -Pattern 'Mandatory Label|BUILTIN\\Administrators|BATCH|INTERACTIVE'
"session: $((Get-Process -Id $PID).SessionId)"
"USERPROFILE: $env:USERPROFILE"
"HKCU readable: $(Test-Path 'HKCU:\Software\Microsoft')"
"HKCU Environment has Path: $($null -ne (Get-ItemProperty -Path 'HKCU:\Environment' -Name Path -ErrorAction SilentlyContinue))"
".ssh exists: $(Test-Path (Join-Path $env:USERPROFILE '.ssh'))"
Add-Type -AssemblyName System.Security
try {
  $b = [IO.File]::ReadAllBytes('C:\ProgramData\AcctBridge\as-alice\dpapi-test.bin')
  "DPAPI: " + [Text.Encoding]::ASCII.GetString([Security.Cryptography.ProtectedData]::Unprotect($b, $null, 'CurrentUser'))
} catch { "DPAPI failed: $($_.Exception.Message)" }
"Credential Manager entries: $((cmdkey /list | Select-String -Pattern 'Target:' | Measure-Object).Count)"
"git credential.helper: $(git config --global --get credential.helper)"
'@
  Set-Content -LiteralPath "$base\in\step.ps1" -Value $step -Encoding Ascii
  $t0 = Get-Date
  schtasks /run /tn '\AcctBridge\as-alice'
  $deadline = $t0.AddSeconds(90)
  while ((Get-Date) -lt $deadline) {
    $d = Get-Item -LiteralPath "$base\out\done.txt" -ErrorAction SilentlyContinue
    if ($d -and $d.LastWriteTime -gt $t0) { break }
    Start-Sleep -Milliseconds 500
  }
  Get-Content -LiteralPath "$base\out\done.txt", "$base\out\step.txt" -ErrorAction SilentlyContinue
  Get-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-alice' | Get-ScheduledTaskInfo | Select-Object LastRunTime, LastTaskResult
} 2>&1 | Tee-Object "$HOME\acctbridge-3.txt"
```

It passes if `whoami` is `desktop-pc\alice`, the label is Medium Mandatory Level, Administrators shows "deny only", the session is 0, and `done.txt` says `status=ok`. Then note whether HKCU, DPAPI and Credential Manager worked.

**Step 4. Repeat step 3 with `alice` fully signed out** (sign it out, or reboot and sign in only as `guest`). DPAPI and HKCU may differ when the target has no other logon session. Then one negative test, in its own block, because it would be a change if it succeeded. It should fail with access denied. If it doesn't, re-enable the task from an elevated shell and tighten the ACL.

```powershell
& { Disable-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-alice' } 2>&1 | Tee-Object "$HOME\acctbridge-4.txt"
```

Undo, only if it succeeded (elevated): `Enable-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-alice'`.

**Step 5. The Surface.** The same blocks, with target `ShreyasJenner` and caller `alice`. Step 2 runs signed in as `ShreyasJenner`. Add `ssh -o BatchMode=yes -T gitea 2>&1 | Select-Object -First 2` to the probe. Run one probe during a Sunshine stream from `alice`, to confirm the stream isn't disturbed.

**Step 6. If a probe shows DPAPI failing,** try the runner-up once for a GCM step. That's a `prompt-as-alice.ps1` that runs `Get-Credential`, then `Start-Process -Credential … -LoadUserProfile -Wait` on the same runner. Compare its probe output.

After the trial, the result goes into the Playbook as a section on the Surface host page plus a tool script. That was follow-up 103. The Omen part and the tool scripts are done. The Surface was follow-up 104, done 2026-12-07 ([results](#the-surface-2026-12-07)).

## Trial results (the Omen, 2026-12-06)

Follow-up 103. Caller `guest`, target `alice`, on Windows 11 Home Single Language (`CoreSingleLanguage`), build 26300. Outputs are in `C:\Users\guest\acctbridge-*.txt` and `C:\Users\Public\Documents\acctbridge-2*.txt`.

**What's on the Omen now (verified 2026-12-06; runner verified 2026-12-07):**
- **Folder:** `C:\ProgramData\AcctBridge\as-alice\`. `AcctBridge` has inheritance removed and gives SYSTEM and Administrators Full, `guest` and `alice` Read & execute. `in\` adds Modify for `guest`, `out\` adds Modify for `alice`. `tmp\` (made by runner v3 on its first run) inherits from `as-alice`, so only Administrators and SYSTEM can write it.
- **Runner:** `runner.ps1` is runner v3 since 2026-12-07 (follow-up 108), the repo's `tools/acctbridge-runner.ps1`, SHA-256 with CRs stripped `BFF051B6A3E398E6D484E22BA6F01D7F4A495290C6BF8F52C8B8E65CC7C5D89B`. Only Administrators and SYSTEM can change it. Runner v2 (`1CE417E9…37B796`) is kept as `runner.ps1.bak-20261207`; undo (elevated) is to copy it back. Output: `C:\Users\Public\Documents\fu108-1.txt`.
- **Leftovers deleted (2026-12-07, follow-up 108):** `runner.ps1.bak-20261206` (the first runner, which ran steps with the admin token) and `dpapi-test.bin` (it held only the text `acctbridge-dpapi-test`).
- **Runner v3 check (2026-12-07, `guest` unelevated, `fu108-2.txt` and `fu108-5.txt`):** the step got `S-1-5-32-544 Group used for deny only` and `S-1-16-8192` (Medium), and `done.txt` read `status=ok … utility=C:\Windows\System32\WindowsPowerShell\v1.0 temp=C:\ProgramData\AcctBridge\as-alice\tmp`. That run took 6 min 52 s (01:02:01 to 01:08:53), so `acctbridge-run.ps1`'s default 120 s timeout expired first and it printed "No done.txt after 120 s". The run finished on its own. PowerShell took 56 s to start in the S4U logon and the compile about 3 min. A game installer was running on the Omen at the time; why it was that slow wasn't looked into. If a step times out, read `out\done.txt` later, or pass `-TimeoutSec`.
- **Task:** `\AcctBridge\as-alice`. Its principal is `alice`, S4U, RunLevel Limited, and it has no trigger. Its DACL is `D:(A;;FA;;;SY)(A;;FA;;;BA)(A;;0x1200a9;;;<guest SID>)(A;ID;0x1f019f;;;BA)(A;ID;0x1f019f;;;SY)(A;ID;FA;;;BA)(A;;FR;;;<alice SID>)`. So `SetSecurityDescriptor` with only a DACL kept the inherited entries, and Task Scheduler added `FR` for the principal. `0x1200a9` is `FRFX`.
- **The other direction, `\AcctBridge\as-guest`** (caller `alice`, target `guest`; set up 2026-12-10 for follow-up 55, verified that day). It was the first direction set up with `-Target`: `acctbridge-setup.ps1 -Caller alice -Target guest -Apply`, run as `alice` elevated, asked for `guest`'s password once. Nobody signed in or out. Dry run and setup: `C:\Users\alice\fu55-3-bridge-dryrun.txt` and `fu55-4-bridge-apply.txt`.
  - **Folder:** `C:\ProgramData\AcctBridge\as-guest\`. `in\` gives `alice` Modify, `out\` gives `guest` Modify, and `runner.ps1` (runner v3, `BFF051B6…C5D89B`) and `tmp\` can be changed only by Administrators and SYSTEM.
  - **Task:** S4U as `guest`, Ready. Its DACL is the same as `as-alice`'s with the two accounts swapped: `FRFX` for `alice`'s SID, `FR` for `guest`'s.
  - **Steps:** two ran from `alice` unelevated, with `-TimeoutSec 900` (`fu55-5-uses-via-bridge.txt`, `fu55-8-check.txt`). Each step ran as `desktop-pc\guest`, Administrators deny-only, Medium, and ended `status=ok … utility=C:\Windows\System32\WindowsPowerShell\v1.0 temp=…\as-guest\tmp`. `ssh homelab` and Ludusavi worked from them.
  - Undo (elevated): `Unregister-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-guest' -Confirm:$false; Remove-Item -LiteralPath 'C:\ProgramData\AcctBridge\as-guest' -Recurse -Force`.
  - The `fu55-*.txt` outputs named here were deleted on 2026-12-10, once recorded.

**Results:**

| Question | With `alice` signed in | With `alice` signed out |
|---|---|---|
| S4U runs on Home | Yes, `LastTaskResult` 0 | Yes |
| Caller can start it (`FRFX` only) | Yes, `schtasks /run` and `Get-ScheduledTaskInfo` both work | Yes |
| Caller can't disable it | "Access is denied" | (not repeated) |
| Token from the task itself | **High, Administrators enabled** (first runner) | (not run) |
| Token of the step (runner v2) | `alice`, Medium, Administrators deny-only, only `SeChangeNotifyPrivilege`; writing to `C:\Program Files` denied | Same |
| Session | 0, so the console isn't touched | 0 |
| HKCU loaded, `USERPROFILE`, `~\.ssh` | Yes, `C:\Users\alice`, yes | Yes |
| DPAPI decrypt of a blob made by `alice` | Admin token: **worked**. Reduced token: "Key not valid for use in specified state" | Reduced token: fails the same way |
| Credential Manager | `cmdkey /list` shows 4 entries (listing only) | 4 |
| Non-ASCII in a step | `acctbridge-run.ps1` writes `step.ps1` with a BOM; `é` and `日` came through | — |

**What changes from the design above:**
- **The task's token is the target's full admin token.** The runner is what keeps steps unelevated. It starts `powershell.exe -EncodedCommand …` with `CreateProcessAsUser`, using a Safer `NORMALUSER` token lowered to Medium. If the token can't be made, nothing runs. So the runner is now the security boundary. Only admins can change it, and the task must never point at anything else.
- **DPAPI:** "no access to encrypted files" holds for the step, but only because of the reduced token. The S4U token itself decrypted the blob. Steps that need GCM, Credential Manager secrets or other DPAPI data go to the runner-up, which hasn't been trialled.
- **Per step, the caller runs** `& tools\acctbridge-run.ps1 -Target alice -Command '…'` (or `-File`). It exits 0 on `status=ok`. Call it in-process. Passing `-Command` through a nested `powershell.exe` mangles inner quotes in PowerShell 5.1.
- **Found on the way:** on the Omen, `guest` could read and write `C:\Users\alice\Documents` unelevated. On the Surface, `alice` gets "Access is denied" on `ShreyasJenner`'s profile. Why: `C:\Users\alice` had an explicit `guest:(OI)(CI)(F)`, granted by accident. It was removed on 2026-12-10 (follow-up 55), so the Omen matches the Surface in this direction. `C:\Users\guest` gave `alice` the same grant. That was removed on 2026-12-10 too (follow-up 111), along with `alice`'s own entries on two Silksong saves. The check then found two more openings. guest's `Desktop` had its own `BUILTIN\Users` Modify, so any account could read and change it, including guest's clone of this repo. And `alice` owned 50 objects in guest's `LocalLow` (copied game saves), so it could have rewritten their ACLs. Both were fixed, along with Users Modify on three Riot Games folders and Everyone Full Control on Cheat Engine's temp folder ([incident](../incidents/2026-12-10-guest-desktop-open-to-alice.md)). Verified 2026-12-10: as `alice` unelevated, guest's profile, Desktop, repo clone, `.ssh` and saves are "Access is denied", while guest's own access, `git` and `ssh` work. So on the Omen, neither account can read the other's profile unelevated. Claude in `alice` reaches guest's files only through `\AcctBridge\as-guest`. Grants to groups and owners in `alice`'s profile, and in the Surface's two profiles, haven't been checked (follow-up 112). Backups: `C:\Users\guest\profile-acl.bak-20261210.txt` (the whole profile, before), and `C:\Users\guest\acl-bak-20261210-fu111\` (the five folders and the owner list). Undo is in the incident and in follow-up 111.
- **Registering for another account fails** (2026-12-06, follow-up 66): an elevated `guest` registering an S4U task with `alice` as principal got "Access is denied" ([incident](../incidents/2026-12-06-s4u-task-register-denied-for-other-account.md)). Why (follow-up 106, 2026-12-07): an admin can register an S4U task for another account only with that account's password, which is then checked and not stored ([Research: registering an S4U task for another account](s4u-task-for-another-account.md)). `syncthing-boot-task.ps1 -User` now takes that route. `acctbridge-setup.ps1 -Target <account>` does the same since 2026-12-07: run from the caller, elevated, it asks for the target's password and needs no sign-in. It first set up a direction that way on 2026-12-10: the Omen's `as-guest` (above).
- **The runner trusts the target's module path and TEMP** (found 2026-12-06, follow-up 66). It runs with the full admin token, autoloads cmdlets from a `PSModulePath` that starts with the target's `Documents\WindowsPowerShell\Modules`, and compiles `Add-Type` through the target's `TEMP`. A planted fake `Microsoft.PowerShell.Utility` took over `Get-Date` in a test. On the Omen, `guest` could write `alice`'s Documents until 2026-12-10 (follow-up 55). The Syncthing launcher (`tools/syncthing-launch.ps1`) already resets both. Runner v3 does too (follow-up 108, 2026-12-07): see the Surface below. It's on the Omen too since 2026-12-07 (above).
- **Step 2b's script** (installing runner v2) printed everything up to "task state after: Ready" but not its final `icacls` listing. A read of the ACLs afterwards showed them unchanged.

## The Surface (2026-12-07)

Follow-up 104. Caller `alice`, target `ShreyasJenner`, Windows 11 Pro (`Professional`), build 26300. The outputs (`C:\Users\Public\Documents\fu104-*.txt`) were deleted on 2026-12-07, once recorded here. The current setup is on [the Surface host page § Accounts](../hosts/surface.md#accounts).

- **`acctbridge-setup.ps1` as a whole** ran clean on its first run, dry run then `-Apply`. The task's DACL came out as on the Omen, with `alice`'s SID in place of `guest`'s.
- **Runner v3** (follow-up 108's repo change) was installed first. It resets `PSModulePath` to the machine's before any cmdlet autoloads, and compiles `Add-Type` through `tmp\` beside it, which only admins can write. Then it gives the step back the target's own TEMP and module path, since steps that write to TEMP would fail in an admin-only folder, and puts its own back when the step ends. `done.txt` records `utility=<where Microsoft.PowerShell.Utility loaded from> temp=<TEMP while compiling>`, and on the Surface it read `C:\Windows\System32\WindowsPowerShell\v1.0` and `…\as-ShreyasJenner\tmp`.
- **The step's token** was the same as on the Omen: Medium, Administrators deny-only, `C:\Program Files` not writable, session 0. `alice` couldn't disable the task.
- **`ssh -o BatchMode=yes -T gitea`** from the step greeted ShreyasJenner, so the S4U task's `~\.ssh\id_gitea` works.
- **A filter catch:** `whoami /groups | Select-String 'BUILTIN\\Administrators'` printed nothing in the step, though the group was there. `whoami /groups /fo csv | ConvertFrom-Csv`, filtered on the SID `S-1-5-32-544`, showed it. Check groups by SID.
- **Not tested:** a step during a Sunshine stream. The user doesn't run steps while streaming.

## Open questions and Unverified

Answered by the Surface (2026-12-07): the same results on Pro, and `ssh` with `~\.ssh\id_gitea` works from the S4U task. Answered by the Omen trial (2026-12-06): S4U runs on Home; HKCU loads whether or not the target is signed in; DPAPI fails with the reduced token; `FRFX` is enough to run the task and read its status; `SetSecurityDescriptor` kept the owner and inherited entries and added the principal's; the integrity level is High from the task and Medium from the runner. Still open:

- Whether a step disturbs a Sunshine stream. Not tested, since steps aren't run while streaming (2026-12-07).
- For the runner-up: that `Get-Credential` plus `Start-Process -Credential` gives a filtered token, a loaded HKCU and working GCM; and that the Secondary Logon service runs on the Omen.
- Whether both accounts on each laptop have passwords. The runner-up and variant C need one; S4U doesn't.
- Where Task Scheduler keeps a stored password (variant C). The API docs say only that it "must be supplied at registration time".
- OpenSSH: whether the Server capability installs on Home, and whether a `Match User` block can replace the shared `administrators_authorized_keys`. Moot unless F is reconsidered.

## Brief

From follow-up 89 (2026-11-28) and the Omen probe of 2026-12-06. No grilling round has been done yet.

1. **Can Claude run a step as the other account without the user switching accounts?** Yes: an on-demand S4U scheduled task per direction, run with `schtasks /run`, reading output from a locked-down folder.
2. **What does the user do per step?** Approve the one tool call (pick). With the runner-up, also type the target's password.
3. **Does anything secret get stored?** Not with the pick. The runner-up types the password each time. A stored-password task (C) or a saved PSCredential would store one.
4. **Elevation?** Once per direction for setup, done from the target account, or from the caller with the target's password (`-Target`, since 2026-12-07). None per use.
5. **Does anything listen?** No. OpenSSH and WinRM would, and both have worse problems.
6. **Which token does the step get?** The target's filtered (unelevated) token, in a non-interactive session. OpenSSH would give an elevated one. *Trial (2026-12-06): the S4U task itself gets the full admin token; the runner gives the step a reduced Medium token.*
7. **Does profile state come out right?** Files in the target's profile and `~\.ssh` key files, yes. HKCU yes (trial). Network credentials no. DPAPI, Credential Manager secrets and GCM no, with the reduced token (trial). Those steps go to the runner-up.
8. **Home vs Pro?** No documented difference for the pick. It works on the Omen (Home; trial, 2026-12-06).
9. **Does it disturb Sunshine or the console?** No. The task runs in a non-interactive desktop and signs no one in or out.
10. **Both directions?** Yes, one task and folder per direction, each set up from its target account or with its password.
11. **Is `C:\Users\Public` enough as the handoff folder?** It works (INTERACTIVE and BATCH have Modify), but any account or batch job could change a staged script. Use a dedicated `C:\ProgramData\AcctBridge` with explicit ACLs.
12. **Undo?** `Unregister-ScheduledTask`, delete the `\AcctBridge` task folder, and remove `C:\ProgramData\AcctBridge`.
