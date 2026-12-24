# Nextcloud

```
Status:     live
Host:       homelab
Exposure:   public (Funnel :10000); also on the tailnet through Caddy
URL:        https://homelab.tail0000.ts.net:10000 (public, used for share links)
            https://drive.example.com (tailnet)
Config:     ~/docker/nextcloud/ (docker-compose.yml; data/ → /var/www/html, the whole webroot including user files)
Depends on: nextcloud_db (MariaDB); nextcloud_redis (file locking); Tailscale Funnel; the 4 TB HDD
            (external storage); Euro-Office for document editing, over the `office` Docker network;
            nextcloud-cron.timer on the host (background jobs)
Per-User:   no; one instance, one account per User (plus admin)
Verified:   2026-10-28 (config, apps, mounts); 2026-11-05 (2FA, version 35.0.1); 2026-12-08 (version 35.0.3, image `nextcloud:35`); 2026-11-18 (trusted_domains,
            office network); 2026-11-22 (Surface desktop client, classic sync; external mounts); 2026-12-06
            (permissions of the external folders, `Games` mount); 2026-12-07 (`www-data` can read all five
            external mounts); 2026-12-12 (images and services of the stack, Redis locking, background jobs,
            log level, connector apps); 2026-12-13 (Apache's upload limit, big browser uploads)
```

## What it's for

The homelab's Google Drive: file storage and sync through the web UI, the desktop client and the iOS app, plus share links (with optional password and expiry) that work for people outside the tailnet. Documents open and are edited in [Euro-Office](euro-office.md), including from the iOS app.

## Why this one

- The first request (2026-06) was "a home server that allows access to files like in gdrive", reachable from outside. Nextcloud is the closest self-hosted equivalent.
- On 2026-07-18 the priority was storage plus share links. **Syncthing was rejected**: it syncs, but has no share links and no web file browser.
- **MariaDB over SQLite**, which slows down as usage grows.
- **Public through Funnel** because share links and shared-document editing must work for people who aren't on the tailnet (ADR 0004).
- Alternatives were looked at again on 2026-09-14 (Seafile, ownCloud Infinite Scale, Pydio Cells and others), with no change.
- **Kept again on 2026-10-29**, after a replacement search prompted by the app feeling heavy to use and the recurring server-side incidents. By then the needs were only the office suite, file sync, web and iOS apps (with **editing documents in the iOS app** as a must) and several users. Share links for outsiders, Calendar and Contacts were no longer needed.
  - **CryptPad + Syncthing** was rejected. Syncthing has no official iOS app, no web file browser and no user accounts. CryptPad keeps its files encrypted in its own drive, which Syncthing can't sync, and can't open or save Office files in iOS Safari.
  - **Seafile** was rejected: its iOS app previews Office files but can't edit them.
  - **OpenCloud + Euro-Office** was the front-runner. It's open source (Apache-2.0 server, GPL apps), needs no database and has an official iOS app. It was set aside because editing from that iOS app is backed by a single user report, with no maintainer confirmation.
  - The server-side clean-up that followed was follow-up 32, done 2026-12-12: Redis for file locking, background jobs running again, the log level back to 2, and `richdocumentscode` disabled. The MariaDB upgrade was split off as follow-up 114. Neither part touches the UI feeling heavy, which was the main complaint. Source: research notes in `.scratch/research/2026-10-29-nextcloud-replacement*.md`, not committed.

## How it's set up

### Containers

Three containers from one stack (verified 2026-12-12):
- `nextcloud_app` (service `app`, image `nextcloud:35`): `8080→80`. Data is a bind, `~/docker/nextcloud/data → /var/www/html`. Since 2026-11-18 it's also on the external `office` network with the alias `nextcloud-app`, which is how Euro-Office reaches it ([Euro-Office](euro-office.md#the-address-rule), follow-up 37).
- `nextcloud_db` (service `db`, image `mariadb:10.6`, running 10.6.28): MariaDB. 10.6 isn't on Nextcloud 35's supported list (10.11 and later), and its series ended in 2026-07. The upgrade to 10.11 is follow-up 114. That the database is in `./db` is from the setup notes, unverified.
- `nextcloud_redis` (service `redis`, image `redis:8-alpine`, since 2026-12-12, follow-up 32): file locking only. It runs with `--save "" --appendonly no`, so it keeps nothing on disk, and a restart clears every lock. It has no port and is on the stack's default network, where Nextcloud reaches it as `redis:6379`.

User files are at `~/docker/nextcloud/data/data/<user>/files/` on the host. The double `data/data` is because `./data` is the whole webroot. The app log is `data/data/nextcloud.log`.

### Settings (verified 2026-10-28)

| Setting | Value |
|---|---|
| `trusted_domains` | `192.0.2.10:8080`, `homelab.tail0000.ts.net:10000`, `localhost`, `drive.example.com`, `nextcloud-app` (indexes 0, 1, 3, 5, 6; verified 2026-11-18) |
| `overwrite.cli.url` | `https://homelab.tail0000.ts.net:10000` |
| `overwriteprotocol` | `https` (`overwritehost` is empty, so both hostnames work) |
| `trusted_proxies` | `127.0.0.1`, `172.22.0.1` (the `nextcloud_default` gateway, i.e. Caddy reaching the container from the host) |

Also verified 2026-12-12 (follow-up 32):

| Setting | Value |
|---|---|
| `memcache.locking` | `\OC\Memcache\Redis`, with `redis` → `host` `redis`, `port` `6379` (no password). Before 2026-12-12 it was unset, so locks lived in the database table `oc_file_locks`. |
| `memcache.local` | `\OC\Memcache\APCu` (unchanged). `memcache.distributed` is unset. |
| `loglevel` | `2` (warnings and errors). It was `0`, debug, and nobody knows since when. |
| background jobs | `cron` mode, run by `nextcloud-cron.timer` (see [Background jobs](#background-jobs)) |

Apache, since 2026-12-13: `~/docker/nextcloud/apache-reqtimeout.conf` is mounted as `/etc/apache2/conf-enabled/zz-reqtimeout.conf`. It sets `RequestReadTimeout … body=0`, because the image's 10-second default made big browser uploads stop by themselves ([incident](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md)). Backup: `docker-compose.yml.bak-20261213`.

The backups from before the 2026-12-12 changes are `~/docker/nextcloud/docker-compose.yml.bak-20261212` and `data/config/config.php.bak-20261212`. Undo for Redis: `occ config:system:delete memcache.locking`, then `occ config:system:delete redis`, then take the `redis` service out of the compose file and run `sudo docker compose up -d --remove-orphans`. Don't put that compose backup back as it is: it has no `apache-reqtimeout.conf` line.

`nextcloud-app` is there because Euro-Office calls back to Nextcloud by that name on the `office` network. It replaced the LAN address `198.51.100.10` (index 4) on 2026-11-18 (follow-up 37), so a change of LAN address no longer breaks document editing ([runbook](../runbooks/document-editing-broke-after-lan-ip-change.md)).

**Enabled apps of note:**
- `eurooffice` 11.0.7 (verified 2026-12-12): the document connector.
- `twofactor_totp` 17.1.0 and `twofactor_backupcodes` 2.0.0-dev.0: **2FA is enforced for all users** (`occ twofactorauth:enforce --on`, follow-up 2). All three accounts have TOTP and backup codes. `bob` enrolled on 2026-11-04. Verified 2026-11-05 with `occ twofactorauth:state` and a login through the public URL. The backup codes are kept in Vaultwarden, which has had 2FA on both accounts since 2026-11-05 (follow-up 22, done). Its recovery codes are in Proton Drive, so neither service depends on the other for recovery. A new account has to set up TOTP at its first login. A client that logs in with the account password (WebDAV, CalDAV or CardDAV) needs an app password instead. The desktop and iOS apps already use app passwords through Login Flow. Undo: `occ twofactorauth:enforce --off`.

**Disabled but installed** (verified 2026-12-12):
- the retired connectors `richdocuments` 11.1.0 and `onlyoffice` 10.1.2 (see the [Collabora](collabora.md) and [ONLYOFFICE](onlyoffice.md) pages);
- `richdocumentscode` 26.4.603, the built-in Collabora server. It was disabled on 2026-12-12 (follow-up 32, with the user's agreement), because it does nothing while `richdocuments` is off. Documents still opened in Euro-Office from the web and the iOS app afterwards. Undo: `occ app:enable richdocumentscode`.
- `nextcloud_announcements` 7.0.0, which shows Nextcloud's own news to admins. It was disabled on 2026-12-12 because its `Crawler` background job loops forever and blocks every other background job ([incident](../incidents/2026-12-12-nextcloud-cron-stuck-in-announcements-crawler.md), follow-up 115). Undo: `occ app:enable nextcloud_announcements`, but read follow-up 115 first.

**Accounts** (confirmed by the user, 2026-10-28): `alice`, `Shreyas` (ShreyasJenner) and `bob` (bob). Server-side encryption is off.

### External storage

Local folders on the 4 TB HDD, mounted into `nextcloud_app` and added with the External storage app:

| Host folder (under `/mnt/hdd-4tb`) | Container path | In the nightly backup? |
|---|---|---|
| `media/manga` | `/mnt/manga` | yes |
| `media/lns` | `/mnt/lns` | yes |
| `backup/vns` | `/mnt/backup/vns` | yes (since 2026-11-15) |
| `media/games` | `/mnt/games` (mount `/Games`, account `Shreyas` only) | partly: `saves` yes (since 2026-11-15), `setups` no (on purpose: installers) |

To copy a game's setup to a laptop, `getsetup` is the better way than a browser download. It goes over SFTP, resumes, and checks every file's SHA-256 ([Syncthing § Getting a game's setup onto a laptop](syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup)).

Nextcloud runs as `www-data` (uid 33) inside the container, while the host folders belong to `alice` (uid 1000). uid 33 gets in as "others", so it needs `o+rx` to open a folder and `o+w` to write to it. The folders' group is `alice`, and `www-data` isn't in it (`alice` is in group `www-data`, which doesn't help here). Verified 2026-12-06:

- `manga`, `lns` and `media/games` are `drwxrwxrwx alice:alice` at the top. `backup/vns` is `drwxrwxrwx www-data:www-data`.
- **`media/games` is writable only at the top and in `setups`** (`setups` and every folder in it have `o+w`). `saves` stays `drwxr-xr-x`, read-only for Nextcloud, because Syncthing writes to `saves/ludusavi`.
- A folder copied in with mode `700` doesn't open in Nextcloud, and the iOS app shows it empty. That happened to `setups` ([2026-12-06](../incidents/2026-12-06-nextcloud-games-setups-unreadable.md)). Verified 2026-12-07 (follow-up 107): `www-data` can read everything under all five mounts. To check again, run as Nextcloud's own user, so the kernel decides:
  ```bash
  sudo docker exec -u www-data nextcloud_app find /mnt/games \( -type d ! \( -readable -executable \) -o ! -type d ! -readable \) -printf '%M %u:%g %p\n'
  ```
  No output means nothing is hidden. Fix a hit with `chmod -R o+rX <host path>` as `alice`, then `occ files:scan`.
- `getfacl`/`setfacl` aren't installed, so there are no ACLs.

To add an external folder, the path must first be mounted into `nextcloud_app` as a compose volume. In Nextcloud you then enter the container path. Apply the compose change with `sudo docker compose up -d`, not `restart`.

### Desktop clients

| Device | Account | Server URL | Mode |
|---|---|---|---|
| the Surface's Windows (`laptop-3`), Windows account `alice` | `bob` | `https://drive.example.com` | classic sync (`virtualFilesMode=off`) with selective sync: Documents, Photos, Videos and VN Save Data are local; Games, LNs, Manga and VNs are unticked. Sync root `C:\Users\alice\Nextcloud`; verified 2026-11-22 |

The tailnet URL needs Tailscale on. The client is Nextcloud Desktop 35.0.3 from winget (`Nextcloud.NextcloudDesktop`). The Omen's Windows has no client. The Surface started on virtual files, which download a file when it's opened. It was moved to classic sync on 2026-11-22 because of the `?` names in LNs and Manga (see Gotchas, [incident](../incidents/2026-11-22-nextcloud-desktop-question-mark-folder-names.md)). An unticked folder isn't on the Surface at all, so use the web UI (or Kavita and Jellyfin) for it. C: has 99.8 GB and about 42 GB free, so the big folders can't be ticked: Manga is 275 GB, VNs 175 GB and Games 16 GB. Kavita's LNs are 4.1 GB. The client's config is `%APPDATA%\Nextcloud\nextcloud.cfg`. It holds no password, but filter it (`Select-String` for `url`, `dav_user`, `virtualFilesMode`) rather than showing it whole.

### Day-to-day commands

```bash
# occ, always as www-data
sudo docker exec -u www-data nextcloud_app php occ <command>

# health (what Uptime Kuma checks; "/" returns a redirect)
curl -s http://localhost:8080/status.php

# rescan after files were changed outside Nextcloud
sudo docker exec -u www-data nextcloud_app php occ files:scan --path="/<user>/files"

# app log
sudo docker exec -u www-data nextcloud_app tail -n 50 /var/www/html/data/nextcloud.log
```

**Bulk import** (when a file can't go through a client):
1. `sudo docker cp <files> nextcloud_app:/var/www/html/data/<user>/files/`
2. `sudo docker exec nextcloud_app chown -R www-data:www-data /var/www/html/data/<user>/files/`
3. `files:scan --path="/<user>/files"`

Skipping the `chown` caused the [2026-10-06 incident](../incidents/2026-10-06-nextcloud-files-imported-with-wrong-owner.md).

### Background jobs

Nextcloud's background jobs run in `cron` mode. Every 5 minutes, `nextcloud-cron.timer` starts `nextcloud-cron.service`, a oneshot that runs `docker exec -u www-data nextcloud_app php -f /var/www/html/cron.php` (set up 2026-12-12, follow-up 32). An `ExecCondition` skips the run when `nextcloud_app` isn't running, as during the nightly backup, so the unit doesn't fail every night. The units are `/etc/systemd/system/nextcloud-cron.{service,timer}`.

Until 2026-12-12 **nothing ran `cron.php` at all**. The mode was `cron`, but there was no crontab and no timer. The last run had been on 2026-08-23, so 3035 of 3046 jobs were overdue. That included log rotation, which left a 23 GB debug log ([incident](../incidents/2026-12-12-nextcloud-background-jobs-not-running.md)). The first run took 3 minutes once the Announcements Crawler was disabled, and later runs take about a second.

```bash
# health: lastcron should be within ~5 minutes of now
O="sudo docker exec -u www-data nextcloud_app php occ"
echo "lastcron=$($O config:app:get core lastcron) now=$(date +%s)"
systemctl list-timers nextcloud-cron.timer --no-pager
sudo journalctl -u nextcloud-cron.service -n 10 --no-pager

# which job a run is stuck in (a reserved job is one that is running, or was killed mid-run)
sudo docker exec nextcloud_db sh -c 'mariadb -u root -p"${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}" nextcloud -e "SELECT id, class, FROM_UNIXTIME(reserved_at) FROM oc_jobs WHERE reserved_at > 0;"'
```

The service is a oneshot, so while one run is stuck the timer starts no other. **A single job that hangs stops every background job.** Nothing alerts on that today (follow-up 116). Undo: `sudo systemctl disable --now nextcloud-cron.timer`, then remove both units and run `sudo systemctl daemon-reload`.

### Gotchas

- **Never point another service at a folder inside Nextcloud's data directory.** Paperless-ngx's consume folder did that, and it deleted every file it consumed ([2026-10-02](../incidents/2026-10-02-nextcloud-files-consumed-by-paperless.md)).
- Don't edit files under `data/data` while Nextcloud runs without running `files:scan` afterwards: the database tracks the metadata. **During a recovery, don't scan at all**, because a scan purges the file cache entries you may need.
- **Deleting a big file from an external folder is slow, and looks stuck.** It's copied from the 4 TB disk to the trash on the NVMe first, which can take minutes while the disk is busy. A second click on delete gives a red error (`423`, locked). Delete big files one at a time and wait. The file then still takes up space, on the NVMe and in the nightly backup, until it's also removed from **Deleted files**. ([2026-12-13](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md#found-on-the-way-a-delete-that-looked-stuck))
- **Cancelling a folder upload keeps the files that had finished.** A single big file leaves nothing. ([2026-12-13](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md#did-it-leave-anything-on-the-disk))
- Don't run scans around 02:30, when the nightly backup stops every stack.
- `docker compose restart` doesn't pick up compose changes such as new volumes. Use `up -d`.
- Installing an app and restarting straight away once left Nextcloud in maintenance mode. `occ upgrade`, then `occ maintenance:mode --off`.
- **A Windows client can't sync a name containing `\ : * ? " < > |`**, and its ignore list can't hide one: the character check runs before the user's patterns. On 2026-11-22 two Kavita series had a `?`: `LNs/So I'm a Spider, So What?` and `Manga/That Girl Is Cute... But Dangerous?` (the folder and its `.cbz` files). The names were kept so as not to disturb Kavita, so a Windows client has to untick LNs and Manga in selective sync, which virtual files don't offer. To list such names: `find /mnt/hdd-4tb/media -name '*[\\:*?"<>|]*'`. ([2026-11-22](../incidents/2026-11-22-nextcloud-desktop-question-mark-folder-names.md))
- Changing the server URL means changing it on every client: log out, re-add the account, and point it at the existing local folder.

## Updating

Through `sudo ./stacks.sh update` (`nextcloud` is in the default list). **The image is pinned to its major, `nextcloud:35`** (since 2026-12-08, follow-up 101; it was `:latest`; backup `~/docker/nextcloud/docker-compose.yml.bak-20261208`). Nextcloud doesn't support skipping major versions, so `update` brings 35.x only. To move to 36, read its upgrade notes and check the apps in use (the eurooffice connector, `twofactor_totp`) support it, then change the tag to `nextcloud:36`, one major at a time. The container upgrades itself on start. If an update fails, check `occ status` and the log before anything else.

`nextcloud_redis` follows `redis:8-alpine` through the same update. It holds nothing, so an update only drops the current locks.

On 2026-12-08, 35.0.1 → 35.0.3: `occ status` showed `versionstring: 35.0.3`, `maintenance: false`, `needsDbUpgrade: false`, and `drive.example.com` answered with its login redirect.

## Gaps

- The `nextcloud_db` mounts (`./db` is from the setup notes). The upgrade from MariaDB 10.6 is follow-up 114.
- Why `cron.php` stopped running after 2026-08-23, and why the log level was `0`. Nothing in the Playbook or on the host says.

## Runbooks

- [A service URL returns 502 or closes the connection](../runbooks/service-url-returns-502.md)
- [Nextcloud can't open, create, move or delete files](../runbooks/nextcloud-cant-write-files.md)
- [`occ files:scan` says another process is already scanning](../runbooks/nextcloud-scan-already-running.md)
- [A big browser upload stops by itself](../runbooks/nextcloud-browser-upload-stops.md)
- [Document editing broke after the host's LAN address changed](../runbooks/document-editing-broke-after-lan-ip-change.md)

## Incidents

- [2026-07-19: desktop client rejected the HTTPS URL](../incidents/2026-07-19-nextcloud-client-rejects-https-url.md)
- [2026-07-19: Nextcloud 502 after turning on Funnel](../incidents/2026-07-19-nextcloud-502-after-enabling-funnel.md)
- [2026-08-05: Nextcloud 502 after re-enabling Funnel](../incidents/2026-08-05-nextcloud-502-after-re-enabling-funnel.md)
- [2026-08-14: Nextcloud down after funneling Collabora](../incidents/2026-08-14-nextcloud-down-after-funneling-collabora.md)
- [2026-08-23: external storage folder was read-only](../incidents/2026-08-23-nextcloud-external-storage-read-only.md)
- [2026-09-02: couldn't create folders in new external storage](../incidents/2026-09-02-nextcloud-external-storage-permission-denied.md)
- [2026-09-12: document editing broke after the LAN address changed](../incidents/2026-09-12-document-editing-broke-after-lan-ip-change.md)
- [2026-09-28: files:scan blocked by a stale lock](../incidents/2026-09-28-nextcloud-scan-blocked-by-stale-lock.md)
- [2026-09-30: couldn't move or delete files in external storage](../incidents/2026-09-30-nextcloud-cant-move-or-delete-files.md)
- [2026-10-02: Nextcloud's files consumed by Paperless-ngx](../incidents/2026-10-02-nextcloud-files-consumed-by-paperless.md)
- [2026-10-04: files:scan blocked by a stale lock again](../incidents/2026-10-04-nextcloud-scan-blocked-by-stale-lock-again.md)
- [2026-10-06: imported files had the wrong owner](../incidents/2026-10-06-nextcloud-files-imported-with-wrong-owner.md)
- [2026-10-28: document editing broke after Euro-Office was switched to Funnel](../incidents/2026-10-28-euro-office-broken-after-funnel-switch.md)
- [2026-11-18: Euro-Office check RED because the iOS app was tested off the tailnet](../incidents/2026-11-18-euro-office-check-red-from-ios-app-off-tailnet.md)
- [2026-11-22: the Surface's desktop client couldn't sync folder names containing "?"](../incidents/2026-11-22-nextcloud-desktop-question-mark-folder-names.md)
- [2026-12-06: Games/setups wouldn't open, and nothing could be moved into Games](../incidents/2026-12-06-nextcloud-games-setups-unreadable.md)
- [2026-12-12: background jobs hadn't run since 2026-08-23](../incidents/2026-12-12-nextcloud-background-jobs-not-running.md)
- [2026-12-12: the first cron run hung in the Announcements Crawler](../incidents/2026-12-12-nextcloud-cron-stuck-in-announcements-crawler.md)
- [2026-12-13: big browser uploads stopped after 10 seconds](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md)
