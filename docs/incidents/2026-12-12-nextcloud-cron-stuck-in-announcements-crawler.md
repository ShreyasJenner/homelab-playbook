# Nextcloud's first cron run hung in the Announcements Crawler

- **Date:** 2026-12-12
- **Status:** open (worked around: the app is disabled; the cause is presumably upstream, unconfirmed)
- **Service:** [Nextcloud](../services/nextcloud.md) (app `nextcloud_announcements` 7.0.0, Nextcloud 35.0.3)
- **Runbook:** none (first occurrence)
- **Source:** verified on homelab, 2026-12-12 (`~/fu32-cron-running.txt`, `~/fu32-cron-probe.txt`, `~/fu32-cron-probe2.txt`, `~/fu32-cron-fix.txt`)

## Symptom

The first run of the new `nextcloud-cron.service` ([background jobs incident](2026-12-12-nextcloud-background-jobs-not-running.md)) didn't finish. After 22 minutes, `php -f /var/www/html/cron.php` had used `00:21:53` of CPU at 96.8%. `nextcloud_db` was idle (`cpu=0.01%`). The only reserved row in `oc_jobs` was `OCA\NextcloudAnnouncements\Cron\Crawler`, reserved at 08:57:50 UTC, 1.7 minutes into the run.

## Cause

**The Announcements app's `Crawler` job loops forever without doing any work.** Its job is to fetch Nextcloud's news feed for admins. Why it loops isn't known, and it hasn't been checked upstream.

Evidence, from the PHP process itself (host PID 2156230):
- `10 R running` in 10 samples over 5 seconds: on the CPU, in user space;
- `utime=148463 stime=690`: almost all of its time was in PHP, not the kernel;
- `rchar`, `wchar`, `read_bytes` and `write_bytes` were unchanged over 10 seconds;
- its only connections were to `nextcloud_db` (`:3306`) and `nextcloud_redis` (`:6379`), with nothing to the internet;
- its last log lines are from 08:57:51, one second after the job started.

**The control:** with the stuck run stopped, the Crawler was run alone with `occ background-job:execute 108027227689066497 --force-execute`, under `timeout 180`. It hit the limit (`real 3m0.052s`, `rc=124`), so it hangs every time.

## Ruled out

- **Real heavy work after the Crawler** (a scan, previews): the six newest `last_run` values were all `08:57:50` with `reserved 0`, and the backlog stayed at 3035. No job had started since the Crawler.
- **Debug logging eating the CPU:** `loglevel` was `0`, but the log grew only 3485 bytes in 10 seconds.
- **Waiting on the network for the feed:** that would use no CPU, and the process was at 96.8%. It also had no outside connection.

## Fix (workaround)

1. Stopped the stuck process (`sudo kill 2156230`). The service logged `status=143`, `Failed with result 'exit-code'`, as expected.
2. Ran the control above. It hung, so the app was disabled: `occ app:disable nextcloud_announcements`.
3. The timer's next run finished the backlog in 3 minutes, and the run after it took 1 second.

This matters because `nextcloud-cron.service` is a oneshot: while one run is stuck, the timer starts no other. **One hanging job stops every background job.** Nextcloud also skips a reserved job for a while (about 12 hours, unverified), so with the app enabled the hang would recur.

**Undo:** `occ app:enable nextcloud_announcements`. Before doing that, rerun the control from follow-up 115 on the new version.

## Still open

Whether a newer `nextcloud_announcements` fixes it, and whether it's reported upstream (follow-up 115).
