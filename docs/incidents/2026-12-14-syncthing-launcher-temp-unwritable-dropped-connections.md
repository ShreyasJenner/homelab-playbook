# Both laptops' Syncthing dropped every connection: the launcher gave it a TEMP it couldn't write

- **Date:** 2026-12-14 (23:40 PST) to 2026-12-15 (00:11)
- **Status:** resolved (2026-12-15)
- **Service:** [Syncthing](../services/syncthing.md) (game saves, on [the Surface](../hosts/surface.md) and the Omen; found during follow-up 93)
- **Runbook:** none (first time)

## Symptom

From 23:40:57 on the Surface and 23:41:01 on the Omen, each laptop's connection to homelab closed about a second after it opened, every 20 s. The laptops' `syncthing.log`:

```
Lost device connection (… device=AAAAAAA …) error="handling index-update for ludusavi: update (insert file): unable to open database file: The system cannot find the file specified."
```

homelab logged the same error as `closed by remote` for the Surface, `connection reset by peer` for the Omen, and `no connected device has the required version of this file` for a Tsukihime backup the Surface had made at 23:46 (26 items stuck at 99.99%). The Surface's REST API showed `connected False`, though Tailscale was up and `Test-NetConnection 192.0.2.10 -Port 22000` succeeded. Until the fix, the Surface's log had 79 connections closed by the error, and the Omen's 220 lines with it.

## Cause

**Syncthing inherited a TEMP folder it couldn't write.** [`tools/syncthing-launch.ps1`](../../tools/syncthing-launch.ps1) sets `TEMP` and `TMP` to `C:\ProgramData\SyncthingBoot\tmp`, so its own `Add-Type` compiles in a folder only Administrators and SYSTEM can change. It then starts `syncthing.exe` with `CreateProcessAsUser` and no environment block, so Syncthing inherits that TEMP. Syncthing runs with the reduced token (Administrators deny-only), and the folder gives `BUILTIN\Users` only `RX`.

Syncthing v2 keeps its index in SQLite (`index-v2\folder.*.db`). Small index updates fit in memory, so syncing worked from the launcher's install (the Omen 2026-12-06, the Surface 2026-12-13) until 2026-12-14. At 23:40 homelab sent both laptops an index update for `ludusavi` large enough that SQLite needed a temp file. Creating it in TEMP failed, so the update failed and Syncthing closed the connection. On reconnect, the same update came again. What made that update large wasn't determined. A likely candidate, from timing only (unverified): a new full Tsukihime backup, `backup-20261215T073952Z`, was made at 23:39:52, 65 s before the first error. Its files arrived along with the deletes of the pruned 11-27 chain, whose files have long paths.

**Ruled out:**
- **Follow-up 93's recreate of homelab's container** (23:49–23:50, which added a mount and the `playtime` folder): the first error was 9 minutes earlier, and the fix changed only the laptops.
- **The laptops' own database files:** all present in `%LOCALAPPDATA%\Syncthing\index-v2` with alice's Full control, and the new `playtime` folder's database was created fine at 23:51 while the error went on.
- **A full disk:** 38.2 GB free on the Surface.
- **The network:** Tailscale direct, TCP 22000 reachable, TLS established before each drop.

## Fix

The launcher keeps the protected TEMP for its own `Add-Type` compile, then sets `TEMP` and `TMP` to `<Syncthing home>\tmp` (`C:\Users\alice\AppData\Local\Syncthing\tmp`) just before starting Syncthing. That folder inherits the home folder's ACL: SYSTEM, Administrators and alice, Full. Nothing else changed: the task, the token, the folder's ACL.

Installed by hand, elevated, as alice, with the task stopped (which stops Syncthing) and started again:
- **Surface** (00:05, `~\fu93-9.txt`): launcher `48EB0A36…` → `CC16F95ACEEF3A014B3D635B0A0516AA540CBFE1162FC9C429072E6A42BA02C6` (SHA-256 with CRs stripped). homelab connected 2 s after the start, `ludusavi` and `playtime` 100% on homelab with `needItems 0` (the 26 items went through), 0 errors since.
- **Omen** (00:11, `~\fu93-omen-1.txt`): the same, from a paste block carrying the launcher (gzip + base64, hash checked before writing). Connected, `ludusavi` 100% on homelab. Its `ludusavi` showed `errors 10` at first: Syncthing couldn't delete two pruned Tsukihime backup folders, "not empty; the contents are probably ignored" (`backup-20261127T223103Z`, `backup-20261213T010248Z-diff`). They cleared by 00:14 (`errors 0`, `needDeletes 0`). At 01:30 both folders were gone from disk and `mapping.yaml` didn't list them (follow-up 124, `~\fu124-1.txt`).

On homelab, the last `no connected device has the required version` warning was at 08:05:27 UTC (00:05:27 PST), a second before the Surface's fixed Syncthing started. Nothing was logged in the 40 minutes after, and both laptops showed `"connected": true` (`~/fu93-13.txt`).

Backups: `C:\ProgramData\SyncthingBoot\syncthing-launch.ps1.bak-20261215` on both laptops. Undo, elevated: `Stop-ScheduledTask 'Syncthing (save sync)'; Copy-Item C:\ProgramData\SyncthingBoot\syncthing-launch.ps1.bak-20261215 C:\ProgramData\SyncthingBoot\syncthing-launch.ps1 -Force; Start-ScheduledTask 'Syncthing (save sync)'`.

**Lesson:** a process started with a reduced token needs its own writable TEMP. Checking a sync's health with a small test file doesn't show this; only an update big enough to spill does.

Outputs: `~\fu93-7.txt`, `~\fu93-8.txt`, `~\fu93-9.txt` on the Surface; `~\fu93-omen-1.txt`, `~\fu93-omen-2.txt` on the Omen; `~/fu93-7.txt`, `~/fu93-13.txt` on homelab.
