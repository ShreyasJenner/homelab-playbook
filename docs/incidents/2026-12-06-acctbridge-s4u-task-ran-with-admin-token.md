# An S4U task set to "Limited" ran its steps with alice's full admin token

- **Date:** 2026-12-06
- **Status:** resolved (2026-12-06)
- **Service:** AcctBridge, the task that runs steps as the other Windows account (follow-up 103, on the Omen: caller `guest`, target `alice`). Design: [Research: running commands in a second Windows account](../research/second-windows-account-commands.md).
- **Runbook:** none (one-off). The fix is in the tools, [`tools/acctbridge-runner.ps1`](../../tools/acctbridge-runner.ps1).

## Symptom

The first probe through `\AcctBridge\as-alice` (16:56, `~\acctbridge-3.txt` as `guest`) ran as `desktop-pc\alice` in session 0 with `status=ok`, but `whoami /groups` showed `Mandatory Label\High Mandatory Level` and `BUILTIN\Administrators … Enabled group, Group owner`. The task's principal was `LogonType S4U`, `RunLevel Limited`, and UAC is on (`EnableLUA` 1). So any process running unelevated as `guest`, Claude included, could run any command as admin `alice` with no UAC prompt. That's the silent elevation the research note ruled OpenSSH out for.

## Cause

An S4U logon is a batch logon, and the account's token isn't split the way an interactive sign-in's is. Task Scheduler didn't filter it for RunLevel Limited, so the task got `alice`'s full admin token. The research note had expected a filtered token, from Microsoft's "a task runs with low level privileges when UAC is turned on" (Security Contexts for Tasks). That sentence doesn't hold for an S4U task whose account is an administrator, at least on Windows 11 Home build 26300.

## Fix

- **Closed first (17:03):** `guest` trying `Disable-ScheduledTask` got "Access is denied" (the planned negative test, `~\acctbridge-4.txt`). The task then disabled itself, in one run as `alice` (`~\acctbridge-5.txt`), and `schtasks /run` said it "could not run because it is disabled". The hole was open from 16:56 to 17:03, and only the probe used it.
- **The runner was replaced** (step 2b, `alice` elevated, `C:\Users\Public\Documents\acctbridge-2b.txt`). The new runner, now [`tools/acctbridge-runner.ps1`](../../tools/acctbridge-runner.ps1), starts the step as its own process, with a Safer "normal user" token (`SaferComputeTokenFromLevel`, `SAFER_LEVELID_NORMALUSER`) lowered to Medium integrity. If that token can't be made, the step doesn't run and `done.txt` says `status=error`. The installed `runner.ps1`'s SHA-256 with CRs stripped is `1CE417E9784DDE02779666A3AE365C675752611509F54E249EC284D66737B796`, the repo's. The old runner is `C:\ProgramData\AcctBridge\as-alice\runner.ps1.bak-20261206`. Undo (elevated): `Disable-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-alice'`, then copy the `.bak-20261206` back. Don't re-enable it with the old runner.
- **Verified (17:06 with `alice` signed in, 17:09 signed out; `~\acctbridge-3b.txt`, `~\acctbridge-4b.txt`):** `alice`, Medium Mandatory Level, Administrators "Group used for deny only", only `SeChangeNotifyPrivilege`, session 0. Writing to `C:\Program Files` was denied.
- **Side effect:** the step lost DPAPI. With the admin token, it decrypted `alice`'s test blob. With the reduced token, it fails with "Key not valid for use in specified state", whether `alice` is signed in or not.
- **The Surface's Syncthing had the same problem** (follow-up 105, closed 2026-12-13). Its `\Syncthing (save sync)` task is S4U as `alice` too, and both `syncthing.exe` processes read `High`. The task had run `syncthing.exe` directly since 2026-11-26. It now starts Syncthing through the launcher that the Omen's task has used since follow-up 66 (2026-12-06), with the same reduced token. Both processes read `Medium`, also after a reboot ([Syncthing](../services/syncthing.md#two-accounts-on-a-laptop)).
- **Found later that day:** the runner itself still runs with the admin token, and it loads cmdlets from the target's `Documents\WindowsPowerShell\Modules` and compiles through the target's `TEMP`. A module planted there would run as admin. That was follow-up 108. Runner v3 fixes it, and it's installed and verified on the Surface and the Omen (2026-12-07). On the Omen, the old runner `runner.ps1.bak-20261206` and `dpapi-test.bin` were deleted the same day, and v2 is kept as `runner.ps1.bak-20261207`.
