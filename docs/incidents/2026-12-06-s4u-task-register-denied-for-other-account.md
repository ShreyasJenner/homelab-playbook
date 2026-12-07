# An elevated guest couldn't register the Syncthing boot task for alice

- **Date:** 2026-12-06
- **Status:** resolved (2026-12-06); cause found and the script fixed on 2026-12-07 (follow-up 106)
- **Service:** [Syncthing](../services/syncthing.md), the Omen's boot task `\Syncthing (save sync)` (follow-up 66)
- **Runbook:** none (one-off)

## Symptom

On the Omen, `tools/syncthing-boot-task.ps1 -User alice -Apply` was run from an elevated PowerShell as `guest`, an Administrator. It installed the launcher in `C:\ProgramData\SyncthingBoot`, then stopped at `Register-ScheduledTask` with `Access is denied` (`HRESULT 0x80070005`). Output: `C:\Users\guest\fu66-1b-apply.txt`. No task was registered, nothing else changed, and Syncthing wasn't running (alice wasn't signed in).

## Cause

The task's principal is `alice` with `LogonType S4U`. Task Scheduler refused to register an S4U task for an account other than the caller's, even from an elevated administrator. Follow-up 106 found why (2026-12-07): Task Scheduler lets an administrator register an S4U task for another account only with that account's password, and it returns access denied without one (MS-TSCH 3.2.5.1.1, [research](../research/s4u-task-for-another-account.md)). The script passed none, because `Register-ScheduledTask` can't take a password with an S4U principal. AcctBridge's setup had always been run from its target account, so the problem hadn't come up before. The script's `-User` parameter had never been tried with another account.

## Fix

The user signed in as `alice` and ran the same script, elevated and without `-User` (`C:\Users\Public\Documents\fu66\fu66-1c-apply.txt`). It registered the task, and the launcher that 1b had installed was backed up as `syncthing-launch.ps1.bak-20261206` (identical) and copied again. **Follow-up 106 (2026-12-07):** with another `-User`, the script now asks for that account's password, checks it before changing anything (so the launcher is no longer installed before a failed registration), and registers the task through the COM API as S4U with the password. The password isn't stored. From `guest`, elevated, `-User alice -Apply` re-registered the Omen's task that way with nobody signing in or out (`C:\Users\Public\Documents\fu106-4.txt`). See [Syncthing § Two accounts on a laptop](../services/syncthing.md#two-accounts-on-a-laptop).
