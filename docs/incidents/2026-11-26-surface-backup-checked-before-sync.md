# A Surface backup was checked on homelab before it had synced

- **Date:** 2026-11-26
- **Status:** resolved
- **Service:** [Syncthing](../services/syncthing.md) (follow-up 73)
- **Runbook:** none (one-off)

## Symptom

During follow-up 73's check, after a restart with only `ShreyasJenner` signed in on the Surface, a RimWorld play made `backup-20261127T031818Z-diff` at 19:18:18 local. On homelab, `ls -t …/ludusavi/RimWorld/` still showed `backup-20261127T030225Z-diff` as the newest. There were 0 conflict copies.

## Cause

The server was checked before the sync had finished. The Surface's `ludusavi` folder went idle at 19:18:38. A second `ls` on homelab a few minutes later listed `031818Z` first.

Ruled out, with one probe on the Surface (`fu73-5-probe.txt`) and homelab's container log (`~/fu73-7-server-log.txt`, deleted on 2026-12-07):
- **No tailnet without alice signed in:** `Test-NetConnection 192.0.2.10 -Port 22000` succeeded, and Syncthing showed `homelab: connected=True`. tailscaled runs in server mode as `alice`. Its 401 to `ShreyasJenner`'s CLI only blocks the command; traffic still flows.
- **alice's Syncthing can't read files written by ShreyasJenner:** there were no folder or pull errors, and the new backup folder has `Authenticated Users:(I)(M)`.
- **The scan missed the files:** the index listed `backup-20261127T031818Z-diff`, with 162/162 files and `needFiles` 0.
- **A dropped connection:** homelab logged the Surface connecting at 03:13:11Z, 25 s after boot. The `Failed to exchange Hello messages … forcibly closed by the remote host` warnings every 20 s until 19:18:54 were extra connection attempts turned away while that first connection stayed up. They're noise, and are now noted on the service page.

## Fix

None needed. Wait for Save sync status to show homelab Up to Date before checking the server.

Also on the way: the drafted check block mixed a `Select-Object` of one shape with objects of others, and PowerShell printed the later ones as blank rows under the first table's columns. Piping each item to its own `Format-List` or `Format-Table` fixed it.
