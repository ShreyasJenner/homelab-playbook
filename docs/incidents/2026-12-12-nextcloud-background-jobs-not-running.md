# Nextcloud's background jobs hadn't run since 2026-08-23

- **Date:** 2026-12-12 (found during follow-up 32)
- **Status:** resolved
- **Service:** [Nextcloud](../services/nextcloud.md)
- **Runbook:** none (first occurrence)
- **Source:** verified on homelab, 2026-12-12 (`~/fu32-precheck.txt`, `~/fu32-cron*.txt`, `~/fu32-loglevel-connectors.txt`)

## Symptom

Nothing visible to Users. The pre-check for follow-up 32 found:

- `backgroundjobs_mode` is `cron`, but `lastcron=1787496560`, which is 2026-08-23, about 111 days before.
- 3035 of the 3046 rows in `oc_jobs` hadn't run in 24 hours.
- `nextcloud.log` was **22,959,532,187 bytes (23 GB)**, at `loglevel=0` (debug).

## Cause

**Nothing ran `cron.php`.** The mode was `cron`, but neither root's nor `alice`'s crontab had an entry, and there was no systemd timer for it. Neither the Playbook nor the host says why the last run was on 2026-08-23. It may have been a single manual run.

What that left undone:

- **Log rotation** is a background job, so the debug-level log grew unrotated to 23 GB. It lives under `~/docker`, so restic backed it up every night.
- **The file-lock cleanup job, and trash and version expiry**, among others. Whether the missing lock cleanup contributed to the two stale-lock incidents ([2026-09-28](2026-09-28-nextcloud-scan-blocked-by-stale-lock.md), [2026-10-04](2026-10-04-nextcloud-scan-blocked-by-stale-lock-again.md)) isn't verified.

## Fix

1. **A timer:** `/etc/systemd/system/nextcloud-cron.{service,timer}` runs `cron.php` as `www-data` in `nextcloud_app` every 5 minutes. It skips a run when the container isn't running. Details are on the [service page](../services/nextcloud.md#background-jobs).
2. **The first run hung** in the Announcements app's Crawler after 1.7 minutes. It was stopped at 27 minutes, and the app was disabled ([separate incident](2026-12-12-nextcloud-cron-stuck-in-announcements-crawler.md)).
3. **The catch-up run**, the timer's next one, took 3 minutes (01:24:09 → 01:27:15 PST, `Result=success`). The run after it took 1 second. Afterwards `lastcron` was 16 seconds behind `now`, nothing was reserved, and only 1 of 69 jobs hadn't run in 24 hours. Most of the 3046 rows had been one-off queued jobs, which are deleted once they've run.
4. **The log:** rotation renamed the 23 GB file to `nextcloud.log.1`. The new log reached 67 MB within minutes at debug level, so `loglevel` was set to `2` (it then grew 0 bytes in 60 seconds). `nextcloud.log.1` (23,142,083,125 bytes) was deleted, with the user's agreement, because at level 2 the next rotation could be months away. `/` went from 141G to 119G used (`~/fu32-oldlog.txt`).

**Undo:** `sudo systemctl disable --now nextcloud-cron.timer`, then remove the two units and run `sudo systemctl daemon-reload`. For the log level, `occ config:system:set loglevel --value=0 --type=integer`. The deleted log can't be restored, apart from older restic snapshots.

## Found on the way

- Nothing alerts when background jobs stop, which is how this went unseen for 111 days (follow-up 116).
- While probing the hung run, `pgrep -f 'php -f /var/www/html/cron.php'` matched the host's `docker exec … php -f …` client first. So one round read the Docker CLI's `/proc` instead of PHP's. Anchor the pattern (`pgrep -f '^php -f …'`) and print `/proc/<pid>/comm` to confirm the process.
