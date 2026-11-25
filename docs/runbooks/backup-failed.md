# The nightly backup failed

Since 2026-11-16 a failed run emails the user: healthchecks.io's check "restic nightly" goes down when the run exits non-zero, or when no run has finished 8 h after it was due ([Restic](../services/restic.md), step 10). If the run succeeded but kept the services down for a long time, see [The nightly backup took long](backup-took-long.md).

## Symptom

- healthchecks.io emails that "restic nightly" is down. The check's event log shows the exit status (`Exit status 1`, …), or only a `/start` with no ending ping (the run hung or is still running), or no ping at all (the timer never started the run).
- `systemctl status restic-docker-backup.service` shows "failed", or the last journal lines don't end in "Backup finished (exit 0)".
- No new snapshot for today.
- B2 hasn't changed.

## Check

```bash
systemctl list-timers restic-docker-backup.timer --no-pager
systemctl status restic-docker-backup.service --no-pager | head -8
sudo journalctl -u restic-docker-backup.service --since -1d --no-pager | grep -E '\[20|ERROR|WARNING|error' | tail -20
findmnt /mnt/backup-hdd; ls -la /mnt/backup-hdd/.backup-drive
lsblk -o NAME,SIZE,MODEL,MOUNTPOINT          # is the 1 TB disk there at all?
sudo journalctl -k -b --no-pager | grep -i -E 'USB HDD|Attached SCSI|USB disconnect|error -71'
R="sudo restic -r /mnt/backup-hdd/restic-repo --password-file /root/.config/restic/password"
$R snapshots --compact | tail -3
sudo docker ps -a --filter status=exited --format '{{.Names}}'     # did every container come back?
```

## Likely causes

| Log line | Cause |
|---|---|
| `ERROR: backup drive not mounted. Aborting; containers untouched.` | One message covers three causes. (1) **The disk isn't attached:** `lsblk` has no 1 TB disk, and the boot's kernel log has only one `USB HDD` (the 4 TB). Its USB plug is loose, and a move or a bump unseats it; fstab's `nofail` lets the boot go on without it. (2) It's attached but not mounted. (3) **The `.backup-drive` marker is missing.** |
| `ERROR: restic backup failed (exit N)` | Restic itself failed: a stale lock after a power cut, a full disk, or a repo problem. |
| `ERROR: restic check failed; NOT mirroring to B2` | The local repo has an error. B2 is deliberately left untouched. |
| `ERROR: B2 sync failed` | rclone couldn't reach B2, or the key or config is wrong. |
| `WARNING: backup disk N% full (85% or more)` | The backup and B2 sync worked, but the backup disk is 85% full or more, so the run ends with exit 1 to send the email (since 2026-11-24). |
| `WARNING: previous B2 sync still running` | The last sync was still uploading (not a failure). |
| `WARNING: failed to start <dir>` | A project didn't come back up after the backup. |

## Fix

- **The email came, but the journal ends in "Backup finished (exit 0)":** the ping itself failed. Look for `curl:` lines in the journal, and check that `/root/.config/restic/healthchecks.env` exists (`sudo ls -l`; never `cat` it).
- **Disk not attached:** reseat its USB plug at the server end, and check that the LED comes on and the disk spins. The kernel log should then show `[sdX] Attached SCSI disk`. Nothing mounts it automatically (`nofail`, no automount), so carry on with the next line.
- **Disk or marker:** `sudo mount /mnt/backup-hdd`; if the marker is missing on the right disk, `sudo touch /mnt/backup-hdd/.backup-drive`. `EXT4-fs (sdX1): recovery complete` on mounting means it lost its connection while mounted. The journal replay is normal, and the run's `restic check` covers the repo.
- **After several missed nights, if the script's paths changed meanwhile,** the first run reads all the media again ([The nightly backup took long](backup-took-long.md)): 5 h 18 min on 2026-11-14. The services are up by then, so it only costs time.
- **Stale lock** (after a crash, a power cut, or a run by hand whose SSH session closed): first check with `pgrep -x restic` that no restic is running, then `$R unlock`, then run again.
- **Check failed:** `$R check` for details. Don't sync to B2 until it's fixed, because B2 is the good copy.
- **B2 sync:** run rclone as root, with the config:
  ```bash
  sudo rclone --config /home/alice/.config/rclone/rclone.conf lsd backblaze:
  ```
  rclone as a normal user gets "permission denied", because the repo is root-only.
- **Backup disk 85% full:** today's snapshot is fine. Time for the bigger disk (follow-up 71). Until it arrives, the space is freed by forgetting snapshots retention doesn't thin, then pruning. `$R snapshots --group-by paths --compact` lists the groups, and old path sets no longer get new snapshots. **Before any `forget`, copy the snapshot files, and make the `forget` stop unless the copy succeeded.** Run the copy inside `sudo sh -c '…'`, because a glob into the root-only repo expands to nothing in your own shell ([incident](../incidents/2026-11-24-restic-forget-ran-after-failed-backup-copy.md)). Run `prune --dry-run` first, then `prune` in a transient unit.
- **A project didn't restart:** `cd ~/docker/<stack> && sudo docker compose up -d`.

Run the whole backup again by hand:

```bash
sudo systemctl start restic-docker-backup.service
journalctl -u restic-docker-backup.service -f
```

## Verify

The journal ends with "Backup finished (exit 0)", `$R snapshots --compact | tail -1` shows today, and "restic nightly" is green again (a run by hand pings it too).

## Related incidents

- [2026-10-11: backup aborted, drive marker missing](../incidents/2026-10-11-backup-aborted-missing-drive-marker.md)
- [2026-11-09: backup disk missing after the server was moved](../incidents/2026-11-09-backup-disk-missing-after-move.md) (five nights without a backup)
- [2026-11-15: a seed run left a stale lock after logout](../incidents/2026-11-15-restic-seed-stale-lock-after-logout.md) (removed before the nightly run)
- [2026-10-22: rclone sync to B2 denied](../incidents/2026-10-22-rclone-sync-permission-denied.md)
- [2026-11-24: a `forget` ran after its backup copy had failed](../incidents/2026-11-24-restic-forget-ran-after-failed-backup-copy.md) (freeing space; recovered from B2)
