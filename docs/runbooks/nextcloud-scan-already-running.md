# `occ files:scan` says another process is already scanning

## Symptom

```
Starting scan for user 3 out of 3 (alice)
Another process is already scanning '/alice'
```

The scan stops for that user every time it's run.

## Check

Is a scan really running?

```bash
sudo docker exec nextcloud_app ps aux | grep -i '[o]cc'
```

If a `files:scan` is listed, let it finish or kill it (`sudo docker exec nextcloud_app kill <PID>`). Check other terminals and tmux sessions too.

## Likely causes

1. **A stale lock from an interrupted scan** (Ctrl+C, an SSH disconnect, a container restart). Since 2026-12-12 locks live in Redis (`nextcloud_redis`, follow-up 32) and expire after about an hour. Before that they lived in the database table `oc_file_locks`, and didn't always clear cleanly. Background jobs, which include the lock-cleanup job, also weren't running from 2026-08-23 to 2026-12-12 ([incident](../incidents/2026-12-12-nextcloud-background-jobs-not-running.md)).
2. **A real scan is still running**, or a desktop client syncing a large folder is holding locks.
3. **The scan overlapped the nightly backup** (about 02:30), which stops every stack.

## Fix

If nothing is running, clear the stale locks, then scan again. First check where locks live: `sudo docker exec -u www-data nextcloud_app php occ config:system:get memcache.locking`.

**`\OC\Memcache\Redis`** (the setup since 2026-12-12): Redis holds only the locks and keeps nothing on disk, so a restart clears them all.

```bash
sudo docker restart nextcloud_redis
sudo docker exec -u www-data nextcloud_app php occ files:scan --path="/<user>/files"     # or --all
```

**Empty** (database locking, as before 2026-12-12; this is what worked in 2026-10). The first command prompts for the MariaDB root password, which lives in `~/docker/nextcloud`'s compose or `.env`; don't paste it on the command line.

```bash
sudo docker exec -it nextcloud_db mysql -u root -p nextcloud -e "DELETE FROM oc_file_locks WHERE 1;"
cd ~/docker/nextcloud && sudo docker compose restart
sudo docker exec -u www-data nextcloud_app php occ files:scan --all     # or --path="/<user>/files"
```

If the table name differs (the prefix isn't `oc_`), find it with `SHOW TABLES LIKE '%file_locks';`.

**Prevention:** done on 2026-12-12 (follow-up 32). Locking moved to Redis (`memcache.locking`), and `nextcloud-cron.timer` makes the background jobs, lock cleanup included, actually run.

## Verify

The scan runs through every user with no "already scanning" line.

## Related incidents

- [2026-09-28: files:scan blocked by a stale lock](../incidents/2026-09-28-nextcloud-scan-blocked-by-stale-lock.md)
- [2026-10-04: files:scan blocked by a stale lock again](../incidents/2026-10-04-nextcloud-scan-blocked-by-stale-lock-again.md)
- [2026-12-12: background jobs hadn't run since 2026-08-23](../incidents/2026-12-12-nextcloud-background-jobs-not-running.md) (related: the lock-cleanup job wasn't running)
