# Nextcloud

```
Status:     live
Host:       homelab
Exposure:   public (Funnel :10000); also on the tailnet through Caddy
URL:        https://homelab.tail0000.ts.net:10000 (public, used for share links)
            https://drive.example.com (tailnet)
Config:     ~/docker/nextcloud/ (docker-compose.yml; data/ → /var/www/html, the whole webroot including user files)
Depends on: nextcloud_db (MariaDB); Tailscale Funnel; the 4 TB HDD (external storage);
            Euro-Office for document editing, over the `office` Docker network
Per-User:   no; one instance, one account per User (plus admin)
Verified:   2026-10-28 (config, apps, mounts); 2026-11-05 (2FA, version 35.0.1); 2026-12-08 (version 35.0.3, image `nextcloud:35`); 2026-11-18 (trusted_domains,
            office network); 2026-11-22 (Surface desktop client, classic sync; external mounts); other compose
            details unverified; 2026-12-06 (permissions of the external folders, `Games` mount); 2026-12-07
            (`www-data` can read all five external mounts)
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
  - Server-side clean-up is follow-up 32. Source: research notes in `.scratch/research/2026-10-29-nextcloud-replacement*.md`, not committed.

## How it's set up

### Containers

Two containers from one stack:
- `nextcloud_app`: `8080→80`. Data is a bind, `~/docker/nextcloud/data → /var/www/html`. Since 2026-11-18 it's also on the external `office` network with the alias `nextcloud-app`, which is how Euro-Office reaches it ([Euro-Office](euro-office.md#the-address-rule), follow-up 37).
- `nextcloud_db`: MariaDB.

From the setup notes (unverified): images `nextcloud:latest` and `mariadb:10.6`, with the database in `./db`. No Redis, so Nextcloud uses database file locking.

User files are at `~/docker/nextcloud/data/data/<user>/files/` on the host. The double `data/data` is because `./data` is the whole webroot. The app log is `data/data/nextcloud.log`.

### Settings (verified 2026-10-28)

| Setting | Value |
|---|---|
| `trusted_domains` | `192.0.2.10:8080`, `homelab.tail0000.ts.net:10000`, `localhost`, `drive.example.com`, `nextcloud-app` (indexes 0, 1, 3, 5, 6; verified 2026-11-18) |
| `overwrite.cli.url` | `https://homelab.tail0000.ts.net:10000` |
| `overwriteprotocol` | `https` (`overwritehost` is empty, so both hostnames work) |
| `trusted_proxies` | `127.0.0.1`, `172.22.0.1` (the `nextcloud_default` gateway, i.e. Caddy reaching the container from the host) |

`nextcloud-app` is there because Euro-Office calls back to Nextcloud by that name on the `office` network. It replaced the LAN address `198.51.100.10` (index 4) on 2026-11-18 (follow-up 37), so a change of LAN address no longer breaks document editing ([runbook](../runbooks/document-editing-broke-after-lan-ip-change.md)).

**Enabled apps of note:**
- `eurooffice` 11.0.6: the document connector.
- `richdocumentscode`: the built-in Collabora server, a leftover kept on purpose.
- `twofactor_totp` 17.1.0 and `twofactor_backupcodes` 2.0.0-dev.0: **2FA is enforced for all users** (`occ twofactorauth:enforce --on`, follow-up 2). All three accounts have TOTP and backup codes. `bob` enrolled on 2026-11-04. Verified 2026-11-05 with `occ twofactorauth:state` and a login through the public URL. The backup codes are kept in Vaultwarden, which has had 2FA on both accounts since 2026-11-05 (follow-up 22, done). Its recovery codes are in Proton Drive, so neither service depends on the other for recovery. A new account has to set up TOTP at its first login. A client that logs in with the account password (WebDAV, CalDAV or CardDAV) needs an app password instead. The desktop and iOS apps already use app passwords through Login Flow. Undo: `occ twofactorauth:enforce --off`.

Retired connectors `richdocuments` and `onlyoffice` are also still installed. These leftovers are recorded, not cleaned up; see the [Collabora](collabora.md) and [ONLYOFFICE](onlyoffice.md) pages.

**Accounts** (confirmed by the user, 2026-10-28): `alice`, `Shreyas` (ShreyasJenner) and `bob` (bob). Server-side encryption is off.

### External storage

Local folders on the 4 TB HDD, mounted into `nextcloud_app` and added with the External storage app:

| Host folder (under `/mnt/hdd-4tb`) | Container path | In the nightly backup? |
|---|---|---|
| `media/manga` | `/mnt/manga` | yes |
| `media/lns` | `/mnt/lns` | yes |
| `backup/vns` | `/mnt/backup/vns` | yes (since 2026-11-15) |
| `media/games` | `/mnt/games` (mount `/Games`, account `Shreyas` only) | partly: `saves` yes (since 2026-11-15), `setups` no (on purpose: installers) |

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

### Gotchas

- **Never point another service at a folder inside Nextcloud's data directory.** Paperless-ngx's consume folder did that, and it deleted every file it consumed ([2026-10-02](../incidents/2026-10-02-nextcloud-files-consumed-by-paperless.md)).
- Don't edit files under `data/data` while Nextcloud runs without running `files:scan` afterwards: the database tracks the metadata. **During a recovery, don't scan at all**, because a scan purges the file cache entries you may need.
- Don't run scans around 02:30, when the nightly backup stops every stack.
- `docker compose restart` doesn't pick up compose changes such as new volumes. Use `up -d`.
- Installing an app and restarting straight away once left Nextcloud in maintenance mode. `occ upgrade`, then `occ maintenance:mode --off`.
- **A Windows client can't sync a name containing `\ : * ? " < > |`**, and its ignore list can't hide one: the character check runs before the user's patterns. On 2026-11-22 two Kavita series had a `?`: `LNs/So I'm a Spider, So What?` and `Manga/That Girl Is Cute... But Dangerous?` (the folder and its `.cbz` files). The names were kept so as not to disturb Kavita, so a Windows client has to untick LNs and Manga in selective sync, which virtual files don't offer. To list such names: `find /mnt/hdd-4tb/media -name '*[\\:*?"<>|]*'`. ([2026-11-22](../incidents/2026-11-22-nextcloud-desktop-question-mark-folder-names.md))
- Changing the server URL means changing it on every client: log out, re-add the account, and point it at the existing local folder.

## Updating

Through `sudo ./stacks.sh update` (`nextcloud` is in the default list). **The image is pinned to its major, `nextcloud:35`** (since 2026-12-08, follow-up 101; it was `:latest`; backup `~/docker/nextcloud/docker-compose.yml.bak-20261208`). Nextcloud doesn't support skipping major versions, so `update` brings 35.x only. To move to 36, read its upgrade notes and check the apps in use (the eurooffice connector, `twofactor_totp`) support it, then change the tag to `nextcloud:36`, one major at a time. The container upgrades itself on start. If an update fails, check `occ status` and the log before anything else.

On 2026-12-08, 35.0.1 → 35.0.3: `occ status` showed `versionstring: 35.0.3`, `maintenance: false`, `needsDbUpgrade: false`, and `drive.example.com` answered with its login redirect.

## Gaps

- **The background jobs mode** (AJAX, Webcron or cron) has never been checked: `occ config:app:get core backgroundjobs_mode`.
- The `nextcloud_db` mounts and the image tags. If the tag is `mariadb:10.6`, it isn't on the current supported list, which starts at 10.11 (follow-up 32).
- **No Redis**, so file locking goes through the database, which is behind the two stale-lock incidents (follow-up 32).

## Runbooks

- [A service URL returns 502 or closes the connection](../runbooks/service-url-returns-502.md)
- [Nextcloud can't open, create, move or delete files](../runbooks/nextcloud-cant-write-files.md)
- [`occ files:scan` says another process is already scanning](../runbooks/nextcloud-scan-already-running.md)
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
