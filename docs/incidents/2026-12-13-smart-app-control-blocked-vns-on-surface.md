# Smart App Control turned itself on and blocked LeyLine and 9-nine on the Surface

- **Date:** 2026-12-13
- **Status:** resolved (2026-12-13)
- **Service:** [Syncthing](../services/syncthing.md) (game saves with Ludusavi, on [the Surface](../hosts/surface.md)'s Windows; found during follow-up 118)
- **Runbook:** none

## Symptom

LeyLine and 9-nine didn't start from their wrapped shortcuts. Ludusavi's console windows opened and closed, and no game process appeared. Symphonic Rain started normally minutes earlier. All three had last run on the Surface on 2026-11-29 and 11-30.

## Cause

**Windows' Smart App Control (SAC) had switched from Evaluation to On** on 2026-11-30, between 10:17 and 10:28. In the CodeIntegrity log, the policy `VerifiedAndReputableDesktopEvaluation` was last activated at 10:17:56, and the enforcing `VerifiedAndReputableDesktop` first at 10:28:43. Nobody is known to have changed it. SAC in Evaluation can turn itself on.

When on, SAC blocks an unsigned program unless Microsoft's cloud check vouches for it. `LeyLine.exe` and `nine_kokoiro.exe` are unsigned, and were blocked on all four launches. `SR_En.exe` is unsigned too, but was allowed. Nobody noticed for two weeks, because neither game was started on the Surface in that time.

Where it shows:
- Ludusavi's log, `%APPDATA%\ludusavi\ludusavi_r*.log`: `Wrapped game command execution failed with: Os { code: 4551 … "An Application Control policy has blocked this file." }`.
- The event log `Microsoft-Windows-CodeIntegrity/Operational`: events 3077 and 3118, with the exe's path and policy `{0283ac0f-fff1-49ae-ada1-8a933130cad6}`.

**Ruled out:**
- **The double launch that was being tested:** with SAC off, the same double launch started both games.
- **The saves or the restore:** Ludusavi's previews were all `Same` after the failed launches.

## Fix

The user turned SAC off in Windows Security → App & browser control → Smart App Control settings. `Get-MpComputerStatus` then showed `SmartAppControlState` `Off` with real-time protection still on, and both games started.

- **Why off:** SAC has [no per-app exception](https://support.microsoft.com/en-us/windows/security/threat-malware-protection/smart-app-control-frequently-asked-questions), and old unsigned VN exes are what this laptop is for. The cost is that unknown unsigned programs are no longer blocked outright, in either account.
- **Undo:** the same page, On. That used to need a reinstall. Updates since April 2026 are reported to allow it, but this wasn't tried here (Unverified).

**Left open:** the Omen's SAC state is unknown. If it's in Evaluation, it could switch on the same way (follow-up 121).

Check, on any Windows laptop, not elevated:

```powershell
(Get-MpComputerStatus).SmartAppControlState
Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-CodeIntegrity/Operational'; Id = 3077 } -MaxEvents 10 | Format-List TimeCreated, Message
```

Output: `~\fu118-1-double-launch.txt` (blocked) and `~\fu118-2-double-launch.txt` (after) on the Surface.
