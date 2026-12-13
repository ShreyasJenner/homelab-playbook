# Backup disk missing after the server was moved: five nights without a backup

- **Date:** 2026-11-09 (found 2026-11-14)
- **Status:** resolved
- **Service:** Restic backup
- **Runbook:** [The nightly backup failed](../runbooks/backup-failed.md)
- **Source:** verified on homelab, 2026-11-14 (`~/fu6-precheck2.txt`, since deleted on 2026-12-07; `~/backupdisk-{1,2,3,3c,3d}.txt`).

## Symptom

From 2026-11-10 to 2026-11-14, every nightly run logged `ERROR: backup drive not mounted. Aborting; containers untouched.` and exited 1. Nobody was alerted. It was found by chance on 2026-11-14 during follow-up 6, when `df /mnt/backup-hdd` printed `/` and `lsblk` didn't list the 1 TB disk at all. The last good run was 2026-11-09 02:37. `media/wns`, added to the backup on 2026-11-13, had never been backed up.

## Cause

The server was moved and rebooted on the morning of 2026-11-09. The journal shows the previous boot ending at 10:43, and the current one starting at 10:58. The user had remembered the move as being on 11-12 or 11-13. The 1 TB USB HDD's USB connector is loose, and the move shifted it. At 10:58 only one USB HDD (the 4 TB, as `sda`) attached. The backup disk never appeared in that boot until the user reseated its plug on 2026-11-14 at 23:37, when it attached cleanly as `sdb`.

fstab mounts it with `nofail` and no automount, so the boot went on without it. Every night, the script's `mount` found no device, and it aborted as it is meant to.

On mounting, ext4 logged `recovery complete`: the filesystem hadn't been unmounted cleanly, so the disk lost its connection while it was still mounted, most likely during the move.

## Ruled out

- **The missing `.backup-drive` marker** (the [2026-10-11 cause](2026-10-11-backup-aborted-missing-drive-marker.md), same log line): the disk wasn't a block device at all, and the marker was there once it was mounted.
- **The disk dropped off while running:** the current boot's kernel log has no `USB disconnect` or reset. The disk was never attached in this boot until the replug.
- **A failing disk:** the replug attached it with no I/O errors, and the mount and `restic snapshots` worked. SMART, first read on 2026-12-13 (follow-up 29, done), says `PASSED` with no bad sectors.

## Fix

- Reseated the USB plug (2026-11-14 23:37). Then `sudo mount /mnt/backup-hdd`: `/dev/sdb1` mounted read-write, and the marker was there. The newest snapshots were `docker` and `media` from 2026-11-09.
- Ran the backup by hand with `sudo systemctl start restic-docker-backup.service` (2026-11-14 23:42). It exited 0 at 06:14 on 2026-11-15, and no container was left exited. The stacks were down from 23:42:41 until 23:44:36, about 2 minutes.
  - `docker` snapshot `0b588b5e`: `using parent snapshot 5ca49b89`, 60.4 GiB processed in 1:01, 1.8 GiB added.
  - `media` snapshot `ddc07178`: `no parent snapshot found, will read all files`, 633.8 GiB processed in **5:18:05**, 97.3 GiB added. The path set had changed when `media/wns` was added on 2026-11-13, and no snapshot was seeded with `--parent` (see [The nightly backup took long](../runbooks/backup-took-long.md)). Restic only uses a parent with the same paths, so it re-read everything. Since the stacks were already up, this cost only time. From the next run on, it has a parent again.
  - The backup disk afterwards: 439 GB of 916 GB used (51%; 24% on 2026-10-28).

## Has it happened before?

Probably. The short boot on 2026-10-11 (12:26–12:34) logged `usb 1-2: device descriptor read/64, error -71` and `device not accepting address`, which is how a device on a bad connection fails to enumerate. It's not proven that this was the backup disk.

## Left over

- ~~A failed backup alerts nobody~~: **done (2026-11-16, follow-up 28).** A failed run now emails through healthchecks.io's check "restic nightly". This incident's first failed night (2026-11-10) would have been noticed that morning.
- **The loose connector:** follow-up 47 (a new cable or strain relief, and a check that runs at boot).
- **NVMe I/O errors on 2026-10-21**, found in the kernel log on the way: one of four stalls, now [their own incident](2026-09-16-nvme-stalls-for-a-minute.md) (open, follow-up 48).
