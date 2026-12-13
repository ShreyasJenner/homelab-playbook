# Restic (nightly backup)

```
Status:     live (since 2026-10-11)
Host:       homelab
Exposure:   n/a (no listener; outbound to Backblaze B2 only)
Script:     /usr/local/sbin/restic-docker-backup.sh (runs as root)
Units:      restic-docker-backup.timer → restic-docker-backup.service (/etc/systemd/system/),
            drop-in restic-docker-backup.service.d/healthchecks.conf (alerting)
Repo:       /mnt/backup-hdd/restic-repo (1 TB USB backup disk), mirrored to B2 bucket restic-backups
Secrets:    restic password: /root/.config/restic/password (600, root); B2 key: rclone.conf (see below)
Depends on: the backup disk mounted with its .backup-drive marker; the 4 TB disk (media paths); rclone and B2
Verified:   2026-11-24
```

## What it's for

A nightly, versioned, encrypted backup of everything needed to rebuild the homelab's services on a new machine (`~/docker`: every stack's compose file, `.env`, config and data), plus the media that's hard to replace. One copy lives on a USB disk next to the server, and one is offsite in Backblaze B2.

## Why this one

- **Restic rather than an rsync mirror:** a mirror copies deletions straight away and keeps no history. Restic keeps deduplicated, encrypted snapshots with retention, and preserves owners, permissions and symlinks. Borg would have done as well.
- **Stop the containers rather than dump each database:** one loop covers every stack and every database engine (MariaDB, Postgres, SQLite), and copying a live database directory can give a corrupt copy. The price is downtime each night, about 1–2 minutes (1 min 37 s on 2026-11-02). Only `~/docker` is backed up with the stacks stopped. The media has no databases in it, so it's backed up after the stacks start again, and a lot of new media no longer lengthens the downtime (follow-up 40; before that it was 1 h 15 min on 2026-11-01).
- **What's included:** `~/docker`, music, light novels, manga, web novels (since 2026-11-13), and the visual novels in `backup/vns` (166 GB) and the game saves in `media/games/saves` (1.1 GB), both since 2026-11-15 (follow-up 6). **Left out on purpose:** TV, anime and movies are too large for the 1 TB disk. So can the game installers in `media/games/setups` (186 GB then, about 140 GiB since six were deleted on 2026-11-24 in follow-up 70), which were left out when the saves went in.
- **B2 rather than OneDrive** for the offsite copy: OneDrive didn't have the space. B2 is pay-as-you-go.
- **Mirror the repo with rclone** rather than keep a second restic repo: the repo already existed on the disk. The mirror only runs if `restic check` passes, so a corrupt local repo isn't copied over the good offsite one.
- The earlier rsync `~/backup.sh` (to a desktop's disk) was never actually running, and is gone.

## How it works

The timer fires at 02:30 (with up to 10 minutes of random delay; `Persistent=true` catches up after downtime). The script then:

1. **Checks the backup disk.** It mounts `/mnt/backup-hdd` if needed, and **aborts without touching any container** unless the disk is mounted *and* `/mnt/backup-hdd/.backup-drive` exists. Without the marker, an unmounted disk would just be an empty folder on the internal disk.
2. **Records the running images** in `~/docker/.image-manifest.txt` (names, image tags and digests), so a restore can use the same versions.
3. **Stops every running project** in `~/docker/*/` with `docker compose stop`. A `trap` makes sure they're started again even if the backup fails.
4. **Backs up `~/docker`** with the stacks stopped:
   ```
   restic backup ~/docker \
     --host homelab --tag docker --exclude-caches --exclude-if-present .nobackup
   ```
5. **Starts the projects again** straight away (`start_all`), before the media, retention and the check. `start_all` runs `docker compose start`, which reuses each container and its image. **The backup never updates a container** (verified 2026-12-04, [incident](../incidents/2026-12-04-containers-never-updated-by-backup.md)). Updates are manual, as described in [Updating containers](../runbooks/updating-containers.md).
6. **Backs up the media** with everything running, as a separate snapshot. The paths are the `EXTRA_PATHS` array near the top of the script, one per line:
   ```
   EXTRA_PATHS=(
     /mnt/hdd-4tb/media/music
     /mnt/hdd-4tb/media/lns
     /mnt/hdd-4tb/media/manga
     /mnt/hdd-4tb/media/wns
     /mnt/hdd-4tb/backup/vns
     /mnt/hdd-4tb/media/games/saves
   )
   restic backup "${EXTRA_PATHS[@]}" \
     --host homelab --tag media --exclude-caches --exclude-if-present .nobackup
   ```
   `media/wns` was added on 2026-11-13 (backup at `restic-docker-backup.sh.bak-20261113`). A new path set starts a new group for `forget` (below), so the media snapshots taken before then are no longer thinned by retention. They stay until forgotten by hand, and cost little space because the data is deduplicated. No snapshot of the new path set was seeded with `--parent`, so its first run (2026-11-14, after five missed nights) read all 633.8 GiB in 5 h 18 min. **When you change `EXTRA_PATHS`, seed the new set** (State, below).
   `backup/vns` and `media/games/saves` were added on 2026-11-15 (follow-up 6, backup at `restic-docker-backup.sh.bak-20261115`). That set was seeded by hand with `--parent ddc07178`: snapshot `1869c220`, 800 GiB processed, 160.5 GiB added (the VNs are 166 GiB), 1 h 22 min. **Run a seed like that as a transient unit** (`sudo systemd-run --unit=<name> -p RequiresMountsFor=/mnt/hdd-4tb -p RequiresMountsFor=/mnt/backup-hdd restic …`). Run in the foreground, it lost its output and left a stale lock when the SSH session closed ([incident](../incidents/2026-11-15-restic-seed-stale-lock-after-logout.md)).
   For either backup, exit code 3 (some files unreadable) counts as a warning. Any other failure ends the script before retention.
7. **Applies retention:** `forget --prune --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --keep-yearly 1`. `forget` groups snapshots by host and path set, so the `docker` and `media` snapshots each keep their own history.
8. **Checks the repo:** `restic check` every night, and on Sundays re-reads 5% of the data.
9. **Mirrors to B2**, only if the check passed: `rclone sync` to `backblaze:restic-backups` with `--b2-hard-delete`, under a lock so two syncs can't overlap. The bucket's lifecycle setting is **Keep all versions**, B2's default (user, from the B2 web UI, 2026-11-24). That doesn't pile up old versions: restic never overwrites a file, and `--b2-hard-delete` deletes files outright rather than hiding them. It also means B2 keeps no copy of what a sync deletes, so a pack pruned locally is gone from B2 after the next sync. The server's rclone (`v1.60.1-DEV`, Debian's package) has no `backend lifecycle` command, so the setting can only be read in the web UI.
10. **Reports to healthchecks.io** (since 2026-11-16, follow-up 28). This is done by the drop-in, not the script: `ExecStartPre` pings the check "restic nightly" with `/start`, and `ExecStopPost` pings it with the run's exit code (`/0`, `/1`, …, or `/fail` if the script was killed). Anything but 0 emails the user as soon as the run ends. The check's period is 1 day, with a grace of 8 h, so a run that never starts, or hangs, also emails, once the grace runs out. The 8 h covers the longest run so far (5 h 18 min). The pings go straight from the host, so they don't depend on the stacks the backup stops, or on Tailscale. Both ping lines start with `-`, so an unreachable healthchecks.io can't fail the backup.
   ```
   [Service]
   EnvironmentFile=-/root/.config/restic/healthchecks.env
   ExecStartPre=-/bin/sh -c '[ -n "$$HC_URL" ] && curl -fsS -m 10 --retry 3 -o /dev/null "$$HC_URL/start"'
   ExecStopPost=-/bin/sh -c '[ -n "$$HC_URL" ] || exit 0; if [ "$$EXIT_CODE" = exited ]; then s=$$EXIT_STATUS; else s=fail; fi; curl -fsS -m 10 --retry 5 -o /dev/null "$$HC_URL/$$s"'
   ```
   The script exits non-zero when the backup disk or its marker is missing, when either `restic backup` fails (other than exit 3), when `restic check` fails, when the B2 sync fails, and, since 2026-11-24, when the backup disk is 85% full or more (follow-up 49). That check is one line just before `log "Backup finished`, so it runs after the backup and the sync. It logs `WARNING: backup disk N% full (85% or more)` and sets the exit code to 1 unless an earlier failure has already set one. It exits 0 on restic's exit 3 (some files unreadable) and when an earlier B2 sync is still running (99). Both of those are warnings in the journal only. `systemctl show` prints `$$` as written; systemd turns it into `$` when it runs the line.

**Excluding something:** put an empty `.nobackup` file in the folder. Loki's and Prometheus's data folders have one (2026-10-28), and so does Jellyfin's subtitle cache, `~/docker/jellyfin/config/data/subtitles` (11 GB, rebuilt by the Subtitle Extract task; 2026-11-27). Their older data stays in existing snapshots until retention removes them.

### Where the secrets live

- **The restic password:** `/root/.config/restic/password`, deliberately not on the backup disk, so a stolen disk can't be read. **Both the local repo and B2 are useless without it.** It's 44 characters (the file is 45 bytes, ending in a newline). There are two other copies, and both opened the repo on 2026-11-24 (follow-up 5, done):
  - **In Vaultwarden.** On its own that would be circular, since restoring Vaultwarden needs this password. The Bitwarden phone app keeps it reachable with the server down: its timeout action is Lock, not Log out, and it unlocks with PIN or biometrics. On 2026-11-24 it unlocked in airplane mode after a force-close, and the entry was there.
  - **In Proton Drive**, the copy that doesn't depend on the server. The user knows the Proton account's password by heart (user, 2026-11-24), so getting to it doesn't need Vaultwarden. The Proton account has no 2FA (user, 2026-11-24), so nothing else is needed to log in. There's deliberately no paper copy.

  To test a copy, see "Running restic by hand" below.
- **The B2 application key:** in `/home/alice/.config/rclone/rclone.conf` (remote `backblaze`), restricted to the one bucket. It's the only remote in the file (`600`, owned by `alice`). The old `onedrive` remote and its token were deleted on 2026-11-24 (follow-up 31), after nothing on the host was found using them. The backup `rclone.conf.bak-20261124` was deleted too (user, 2026-11-24). `rclone.conf` isn't in any restic snapshot, so no copy of the token is left on the host. rclone's access wasn't revoked in the Microsoft account, because which account it was isn't known (user, 2026-11-24). With no copy left, the token should stop working unused, typically after about 90 days.
- **The healthchecks.io ping URL:** `/root/.config/restic/healthchecks.env` (600, root), one line `HC_URL=<RESTIC_PING_URL>`. It's a credential: anyone with it can mark the check up or down. The real value is also in the healthchecks.io dashboard (check "restic nightly"). It's an `EnvironmentFile` rather than an `Environment=` line, so `systemctl show` lists only the file's path.
- The repo itself contains every `.env` file, encrypted by restic.

### State on 2026-11-24

- **The backup disk: 592 of 916 GB (68%), 279 GB free**, after follow-up 49. 28 snapshots, `restic check` clean.
- **Growth is about 1.7 GB a night,** not the ~100 GiB a week estimated on 2026-11-15: 598 → 613 GB from 11-15 to 11-24. `docker` adds mostly under 1 GiB a night (9.8 GiB on 11-23, when `syncthing` first appeared), and `media` adds nothing most nights (3.4 GiB on 11-19, 4.3 GiB on 11-23). The earlier estimate came from manga bursts and the VN seed, and one burst can still add about 100 GiB in a night.
- **The 9 oldest combined snapshots (2026-10-11 to 10-31) were forgotten and pruned:** 21.6 GiB freed, 613 → 592 GB. `065ab845` (2026-11-01) is kept as the last combined snapshot, the oldest restore point for `~/docker`. The step meant to back up their snapshot files failed unnoticed, and the undo was recovered from B2 ([incident](../incidents/2026-11-24-restic-forget-ran-after-failed-backup-copy.md)).
- The script backup from that change is `restic-docker-backup.sh.bak-20261124`.

### State on 2026-11-16

- The first nightly run with the healthchecks.io pings: 02:36:57 to 05:00:56, exit 0, no curl errors in the journal. The stacks were all started again by 02:38:41, so services were down for about 1 min 44 s.
- The run took 2 h 24 min, almost all of it after the stacks were up. The cause wasn't checked. Most likely it's the B2 mirror uploading the 160.5 GiB that the 2026-11-15 seed added (unverified).

### State on 2026-11-15

- No backup ran from 2026-11-10 to 2026-11-14: the backup disk had come unplugged when the server was moved ([incident](../incidents/2026-11-09-backup-disk-missing-after-move.md)). A run by hand on 2026-11-14 exited 0: `docker` 60.4 GiB (1 min 1 s), `media` 633.8 GiB (5 h 18 min, no parent, 97.3 GiB added).
- The backup disk: 439 GB of 916 GB used (51%) after that run. Adding the VNs and game saves (follow-up 6) took it to **598 GB (69%), 272 GB free**. 28 snapshots.

### State on 2026-11-02

- Each night now makes two snapshots: `docker` (`~/docker`, 63.9 GiB) and `media` (329.0 GiB). The first split run, on 2026-11-02, took 42 s for `~/docker` and 2 s for the media.
- The first `docker` and `media` snapshots were seeded by hand on 2026-11-01 with `--parent` set to the last combined snapshot. Without that, neither new path set would have had a parent, and the first `~/docker` run would have read all 64 GiB with the stacks stopped. The `docker` seed was taken with the databases live, so it was forgotten once the 2026-11-02 run had worked.
- The 10 combined snapshots (2026-10-11 to 2026-11-01, `~/docker` and media together) are a path set of their own, which `forget` keeps applying the policy to. No new snapshots join it, so it won't be thinned beyond what the policy keeps. On 2026-11-24 all but the newest (`065ab845`) were forgotten by hand (follow-up 49).
- On 2026-10-28: repo 207 GB on the 916 GB backup disk (24% used).
- B2 has space alerts, but no cap.
- The latest snapshot contains the data of Nextcloud, Vaultwarden, Gitea, Memos, Mindwtr, Actual Budget, Uptime Kuma and ntfy.

## Running restic by hand

The repository and password only exist inside the script, so pass them every time. This form never prints the password:

```bash
R="sudo restic -r /mnt/backup-hdd/restic-repo --password-file /root/.config/restic/password"
$R snapshots --compact
$R ls latest --tag docker /home/alice/docker/<stack>
sudo journalctl -u restic-docker-backup.service --since today --no-pager | tail -20
```

`journalctl` needs `sudo` here: without it, it prints only a hint and no lines.

**Testing a copy of the password:** leave out `--password-file`, and restic prompts for the password. Nothing echoes, and nothing is written to disk:

```bash
sudo restic -r /mnt/backup-hdd/restic-repo --no-lock snapshots --tag docker --latest 1 --compact; echo "restic exit $?"
```

Exit 0 means the copy is right, and exit 12 means it's wrong. **Don't pipe it through `tee` or `2>&1`.** The prompt needs the terminal, and without it restic fails with `unable to read password: inappropriate ioctl for device` (exit 1) before reading anything ([incident](../incidents/2026-11-24-restic-password-prompt-without-terminal.md)).

A bare `latest` is the newest snapshot of any kind, which is usually the `media` one. Narrow it with `--tag docker` or `--tag media`.

## What isn't backed up

- **Docker named volumes** (in `/var/lib/docker/volumes`): Euro-Office's config and logs, plus leftovers from retired services, among them Invidious's database (accounts and subscriptions, kept since its retirement on 2026-12-07).
- **Host configuration:** fstab, `/etc/tmpfiles.d/nvme-power.conf`, the Docker drop-in and `daemon.json`, the restic script and units (with the healthchecks.io drop-in and `healthchecks.env`), ufw rules, Tailscale state, `rclone.conf`, and the restic password itself.
- **Media:** TV, anime, movies and `media/games/setups` on the 4 TB disk (on purpose; see "Why this one").

## Known gaps

- **Downtime still depends on `~/docker`.** A big change there (a large Nextcloud upload, or a stack folder moved or renamed so restic has no parent for it) still keeps every stack down while restic reads it. Media no longer does (follow-up 40, done 2026-11-02).
- **A stack that doesn't start again after the backup doesn't alert.** The script only logs `WARNING: failed to start <dir>`, from its `EXIT` trap, which can't change the exit code, so the run still ends 0 and the "restic nightly" check stays green. Kuma catches it if the stack has a monitor. The other warnings don't alert either: restic's exit 3, and a B2 sync skipped because the last one was still running. Failed runs have emailed since 2026-11-16 (follow-up 28). Before that, five nights in November 2026 went by unnoticed.
- **The backup disk is 68% full** (2026-11-24, 279 GB free). The run emails once it reaches 85%, and a bigger disk is follow-up 71.
- **The backup disk's USB plug is loose.** A bump unseats it, and nothing mounts the disk again after it's reseated (follow-up 47).
- **Only one restore has been tested** (Navidrome, 2026-10-15). Not Vaultwarden, not Nextcloud, nothing from B2 (follow-up 30).
- **A failing backup disk wouldn't alert anyone** until a run failed. The disk was healthy on 2026-12-13, when SMART was first read (`PASSED`, no bad sectors; follow-up 29, done, [numbers](../hosts/homelab.md#disks)). `smartd` now watches it, but its alerts go nowhere yet (follow-up 120).

## Runbooks

- [The nightly backup failed](../runbooks/backup-failed.md)
- [The nightly backup took long](../runbooks/backup-took-long.md)
- [Restoring from the backup](../runbooks/restoring-from-backup.md)

## Incidents

- [2026-10-02: Nextcloud's files consumed by Paperless-ngx](../incidents/2026-10-02-nextcloud-files-consumed-by-paperless.md) (before any backup existed)
- [2026-10-11: backup aborted, drive marker missing](../incidents/2026-10-11-backup-aborted-missing-drive-marker.md)
- [2026-10-11: restore test gave an empty compose file](../incidents/2026-10-11-restore-test-empty-compose-file.md)
- [2026-10-22: rclone sync to B2 denied](../incidents/2026-10-22-rclone-sync-permission-denied.md)
- [2026-11-01: backup kept every service down for 1 h 15 min](../incidents/2026-11-01-backup-downtime-after-hardlink-conversion.md)
- [2026-11-09: backup disk missing after the server was moved](../incidents/2026-11-09-backup-disk-missing-after-move.md) (five nights without a backup)
- [2026-11-15: a seed run left a stale lock after logout](../incidents/2026-11-15-restic-seed-stale-lock-after-logout.md)
- [2026-11-24: a `forget` ran after its backup copy had failed](../incidents/2026-11-24-restic-forget-ran-after-failed-backup-copy.md) (recovered from B2)
- [2026-11-24: the password prompt failed inside a `tee` block](../incidents/2026-11-24-restic-password-prompt-without-terminal.md)
- [2026-12-04: no container had been updated since about 2026-10-30](../incidents/2026-12-04-containers-never-updated-by-backup.md) (the backup restarts containers but doesn't update them)
