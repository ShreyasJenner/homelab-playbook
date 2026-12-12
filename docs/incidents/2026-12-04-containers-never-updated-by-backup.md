# No container had been updated since about 2026-10-30

- **Date:** 2026-12-04
- **Status:** resolved (works as designed; updates stay manual by choice)
- **Service:** `stacks.sh`, Restic backup
- **Runbook:** [Updating containers](../runbooks/updating-containers.md)
- **Source:** verified on homelab, 2026-12-04.

## Symptom

A container was still on an old major release on 2026-12-04, although `:latest` had moved on 2026-11-14. The user had assumed that the nightly backup updated the containers when it started them again.

## Cause

Nothing updates containers automatically. The backup script stops each running project with `docker compose stop` (line 59 of `/usr/local/sbin/restic-docker-backup.sh`) and starts it again with `docker compose start` (line 42). Both keep the existing container and its image, so every container is restarted each night (started about 10:40 UTC = 02:40 PST) on the same image. Updates only happen when `./stacks.sh update` is run by hand, and no full update had been run since about 2026-10-30.

The last local pull or tag date of each running image (`Metadata.LastTagTime`) was between 2026-08-19 and 2026-10-30 for every image, except:
- `syncthing` (2026-11-22, set up that day);
- `jellyfin` (2026-11-27, moved to the `:12` tag).

## Ruled out

- **The backup script pulls or runs `up -d`:** its only compose verbs are `stop`, `start` and `ps`.
- **A scheduled update:** there was no crontab for root or alice, no update timer among the timers (invidious-restart, lrcget-fetch, restic-docker-backup, wifi-rate-check), and no Watchtower, Diun or Ouroboros container.

## Fix

None to the host. A nightly `pull` plus `up -d` in the backup script was drafted: pull before stopping, `up -d` after the `~/docker` snapshot, exit 1 if an update fails. The user decided against it, because it would apply releases unattended and nearly every image follows `latest`. They will run `./stacks.sh update` themselves after checking that new releases are safe. The images were about five weeks behind on 2026-12-04 (follow-up 101). That catch-up update was done on 2026-12-08 (follow-up 101, done), except Syncthing (follow-up 110, done 2026-12-12). It needed `sudo ./stacks.sh`: the runbook's `./stacks.sh` was denied the Docker socket ([2026-12-08](2026-12-08-stacks-sh-docker-permission-denied.md)).
