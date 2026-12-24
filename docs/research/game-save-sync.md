# Research: game save sync between Windows laptops

```
Question:   How should saves and settings of DRM-free visual novels (GOG, JAST) and other non-Steam
            PC games follow the user from one Windows laptop to the other, safely and automatically,
            with the data landing in media/games/saves on homelab? Pick one setup and a runner-up.
Researched: 2026-11-22, from GitHub repos (READMEs, docs, source, changelogs, issues) and the GitHub API,
            official docs (Ludusavi, Syncthing, Nextcloud, Ren'Py, Unity, Playnite, GameVault),
            the Ludusavi manifest (data branch), PCGamingWiki's API, Docker Hub. No host access.
Fits:       Ludusavi on both Windows laptops, plus Syncthing as a new service on homelab
            (Docker Compose in ~/docker/syncthing/, sync port on the tailnet address only,
            GUI tailnet-only behind Caddy), writing into media/games/saves/ludusavi
```

Game saves live in `/mnt/hdd-4tb/media/games/saves` (1.1 GB) on the 4 TB USB disk, next to the installers in `media/games/setups` (186 GB). [Nextcloud](../services/nextcloud.md) mounts `media/games` as External storage at `/mnt/games`. It runs as `www-data` (uid 33), while the host folders belong to uid 1000. It's reachable on the tailnet at `https://drive.example.com`, 2FA is enforced (so WebDAV clients need an app password), and it has no Redis, so file locking goes through the database. [Restic](../services/restic.md) has backed up `media/games/saves` every night (about 02:30) since 2026-11-15. The stacks stop for 1–2 minutes during that run. No save-sync service exists, and nothing below has been run on the host or on the laptops.

Repo numbers are from the GitHub API on 2026-11-22 unless dated otherwise. "Open" is GitHub's `open_issues_count`, which includes PRs.

## Summary

**Decided 2026-11-22:** the recommended setup below, with plain wrapped shortcuts, no Playnite and no GOG Galaxy cloud (Brief, Q16–Q23). **Installed 2026-11-22:** [Syncthing](../services/syncthing.md) on homelab. **The Omen's Windows was set up the same day** (follow-up 52): SyncTrayzor, Ludusavi, and one VN tested end to end. **The Surface's Windows followed that evening** (follow-up 53), and a switch test went Omen → Surface → Omen with Hentai Prison without a conflict ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)).

1. **Recommended: Ludusavi on each laptop, wrapped around every game launch, with its backup folder synced by Syncthing through a new Syncthing container on homelab.**
   - [Ludusavi](https://github.com/mtkennerly/ludusavi) knows where saves live, from a manifest built from PCGamingWiki. It also handles registry saves, which no file-sync tool can.
   - Each desktop shortcut runs `ludusavi wrap --force --ask-downgrade --gui --name "<title>" -- <game.exe>`. That restores the latest backup, starts the game, and backs up when the game closes. `--ask-downgrade` stops and asks whenever this would put older data over newer.
   - Syncthing keeps the backup folder the same on both laptops and on homelab. homelab is the always-on peer, which matters because only one laptop is on at a time. It writes into `media/games/saves/ludusavi`, so restic covers it.
   - Two machines that diverge are caught twice. Syncthing keeps both copies of any file changed on both sides, as a conflict copy, and flags it. Ludusavi keeps several backups per game. Restic is the third net.
   - The cost is one new service. It wins on the top-weighted criterion: the conflict and versioning behaviour is documented and doesn't depend on Nextcloud.
2. **Runner-up: the same Ludusavi setup, with the backup folder synced by the Nextcloud desktop client instead.** No new service. Conflicts are also kept as copies, but only on the machine that made them. Whether Nextcloud keeps file versions on External storage is Unverified. It also ties save sync to Nextcloud's health, which has a long incident list (stale locks, External storage permissions). Choose this if no new service matters more than those two points.
3. **Third: Ludusavi's built-in rclone sync, straight to Nextcloud WebDAV (or SFTP to the host).** Nothing to install beyond Ludusavi and rclone. But every switch of machine shows a "local and cloud are in conflict, upload or download?" prompt that doesn't say which side is newer. Choosing upload by mistake replaces the newer copy on the server.
4. **Launcher:** keep plain desktop shortcuts, each pointing at `ludusavi wrap`. Playnite with the official Ludusavi plugin is comfortable, but the plugin's restore-before-play runs `restore --force` without `--ask-downgrade`, and it's off by default. Using it would weaken must-have 1. Playnite's global game scripts can call Ludusavi with the right flags instead ([Launchers](#launchers-playnite-gog-galaxy-heroic)).
5. **Complement, not a store:** GOG Galaxy cloud saves are supported by every GOG visual novel sampled. Galaxy is closed source and its cloud belongs to GOG, so it can only be an extra copy. Don't let Galaxy and Ludusavi restore the same game.
6. **Watch:** Hoard and OpenSave are new (May 2026), purpose-built save-sync tools that detect divergence and keep versions. Both are young and mostly written by one person, and Hoard's changelog lists real save-loss bugs fixed in 2026. Game Backup Monitor (since 2015) detects running games without wrapping the shortcut, but its restore doesn't check whether the local save is newer.

## Comparison

Criteria are in the brief's weight order. "Must-haves" means: (1) never silently overwrite newer with older, (2) data ends up in `media/games/saves`, (3) open source and self-hosted store.

| | 1. Conflict safety | 2. Automatic | 3. Effort per new VN | 4. Windows ↔ Windows | 5. Upkeep on homelab | Must-haves |
|---|---|---|---|---|---|---|
| **A. Ludusavi wrap + Syncthing** (recommended) | `--ask-downgrade` on restore and backup; Syncthing conflict copies on every device; staggered versions on the server; N Ludusavi backups per game | Yes, if the game is started from its wrapped shortcut and Syncthing has synced | Low: if in the manifest, one shortcut; else one entry in a shared secondary manifest | Yes; registry saves included | New container (~1 small Go process) | All three |
| **B. Ludusavi wrap + Nextcloud desktop client** (runner-up) | Same Ludusavi checks; conflict copy kept only on the local machine; Nextcloud versions on External storage Unverified | Same as A | Same as A | Yes | None new; depends on Nextcloud and its locking | All three (2 depends on uid 33 write access, Unverified) |
| **C. Ludusavi wrap + rclone cloud** (WebDAV or SFTP) | Detects any difference, but asks "upload or download" without saying which is newer; with `--force` the conflict is skipped silently and nothing is uploaded | A prompt at every machine switch | Same as A | Yes | None new | All three, if the prompt is answered right |
| **D. Syncthing on the live save folders** (no Ludusavi) | Conflict copies + server versions, per file; game uses the newer-mtime file | Fully automatic | High: find the path by hand, add a folder on 3 devices | Files only, no registry | New container | All three |
| **E. Nextcloud client on the live save folders** | Local conflict copy; versions Unverified | Fully automatic | High: one folder sync connection per game per laptop | Files only | None new | All three |
| **Playnite + Ludusavi plugin** (layer on A/B) | Plugin restore lacks `--ask-downgrade` | Yes, from Playnite | Low; per-game tags | Yes | None | Weakens 1 |
| **Game Backup Monitor** + synced folder | Auto-restore of new backups, no newer-local check documented | Yes, by process detection | Low–medium (own list, or untested Ludusavi import) | Yes | Same as the sync layer | 1 unclear |
| **Hoard** (self-hosted server) | Refuses pushes that fell behind; full version history | Yes, watches saves | Low (Ludusavi manifest) | Yes, incl. registry | New container; opaque blob store | 2 only as blobs |
| **OpenSave** | Divergence by sync lineage; snapshots | Yes | Low (Ludusavi manifest) | Yes | Direct sync needs both on; WebDAV mirror for hand-off | 2 only as snapshots |
| **GOG Galaxy cloud** | GOG's own conflict prompt | Only when launched from Galaxy (Unverified) | None for supported GOG titles | Yes | None | Fails 2 and 3 |
| **Manual copy** (baseline) | None | No | Look up each path | Yes | None | Fails 1 in practice |

## The recommended setup

### What goes where

**Each Windows laptop:**
- **Ludusavi** v0.31.0 (2026-04-04), portable exe or Winget ([README](https://github.com/mtkennerly/ludusavi#installation)). 6 601 stars, 64 open, last push 2026-11-09 (GitHub API, 2026-11-22). Its config is `%APPDATA%\ludusavi\config.yaml` ([application folder](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/application-folder.md)).
- **Syncthing**, through **SyncTrayzor v2** (GermanCoding's fork, v2.2.0 on 2026-07-18, 2 254 stars, last push 2026-11-11). It's a tray app that alerts on file conflicts and has a conflict-resolving tool ([README](https://github.com/GermanCoding/SyncTrayzor)). Syncthing's own docs list it as the Syncthing v2 fork ([contrib](https://docs.syncthing.net/users/contrib.html)). The original canton7/SyncTrayzor is archived and says it's unmaintained ([README](https://github.com/canton7/SyncTrayzor)). The alternative is **Syncthing Windows Setup** (v2.1.1, 2026-10-15, 4 645 stars), an installer with autostart and firewall rules but no tray conflict alerts ([README](https://github.com/Bill-Stewart/SyncthingWindowsSetup)). Syncthing itself has "no official installer" for Windows ([autostart docs](https://docs.syncthing.net/users/autostart.html)).
- **Tailscale**, already planned for every Windows install.

**homelab:**
- **Syncthing** v2.1.7 (2026-10-21; `syncthing/syncthing` on Docker Hub, `latest` = `2.1.7`, Docker Hub API 2026-11-22). 90 706 stars, 406 open. It would be installed later by the install skill. Outline below.

### Ludusavi settings (both laptops)

- **Backup and restore path:** `C:\GameSaves\ludusavi`, the Syncthing folder. `backup.path` and `restore.path` are separate settings, so set both ([config example](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/configuration-file.md)). Ludusavi's docs name this pattern: "If you use something like Syncthing … you can set Ludusavi's backup target to that local folder" ([cloud backup](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/cloud-backup.md)). Cloud sync stays off.
- **A root for install folders:** an "Other" root `C:\Games`, whose direct children are the games. Without it, Ludusavi can't resolve `<base>` paths, which are saves kept in the install folder ([roots](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/roots.md)). Install each game to the **same path on both laptops**. Ludusavi stores absolute paths on purpose ([backup structure](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/backup-structure.md)).
- **Same Windows user name on both, or redirects.** If the user folders differ, add a bidirectional redirect on each laptop, such as `C:/Users/<name-on-this-laptop>` → `C:/Users/main` ([redirects](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/redirects.md)). Whether the two names match is an open question.
- **A shared secondary manifest** for games the main manifest misses: `manifest.secondary: [{path: C:/GameSaves/ludusavi/vn-manifest.yaml}]` ([config schema](https://github.com/mtkennerly/ludusavi/blob/master/docs/schema/config.yaml)). The file sits in the synced folder, so an entry written once works on both laptops. GUI custom games live in each laptop's own `config.yaml`, which isn't synced ([custom games](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/custom-games.md); a request to import and export them is still open, [#217](https://github.com/mtkennerly/ludusavi/issues/217)).
- **Retention**, for example 2 full × 5 differential backups per game. Excess backups are deleted per game on each new backup, and a locked backup is kept forever ([retention](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/backup-retention.md)). The zip format makes each backup one file, which suits a synced folder. That it changes conflict behaviour is Unverified.

### The wrapped shortcut

Target of each game's desktop/Start-menu shortcut:

```
"C:\Tools\ludusavi\ludusavi.exe" wrap --name "<Ludusavi title>" --force --ask-downgrade --gui -- "C:\Games\<Title>\<game>.exe"
```

- `wrap` restores before launch and backs up after the game exits ([launch wrapping](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/game-launch-wrapping.md)). The maintainer says the restore step exists "in case you need to sync backups between multiple computers" ([#558](https://github.com/mtkennerly/ludusavi/issues/558)).
- `--force` drops the routine confirmations. `--ask-downgrade` (added in v0.30.0, 2025-11-09) "ignores `--force`". On restore it asks if any live file is newer than the backup. On backup it asks if the backup is newer than the live data ([CLI help](https://github.com/mtkennerly/ludusavi/blob/master/docs/cli.md), [changelog](https://github.com/mtkennerly/ludusavi/blob/master/CHANGELOG.md)). The check compares file modification times, and doesn't cover the registry ([`is_downgraded_restore`](https://github.com/mtkennerly/ludusavi/blob/master/src/scan/preview.rs)).
- `--gui` shows dialogs instead of console prompts.
- Per-game opt-in is just which shortcuts are wrapped.
- Unverified: whether a console window flashes, and which working directory the game gets. Set the shortcut's "Start in" to the game folder. A game whose exe is only a launcher that exits straight away would be backed up too early.

### Syncthing settings

- **One folder**, ID for example `ludusavi`. The laptops use `C:\GameSaves\ludusavi`, and homelab uses the bind mount below.
- **Staggered versioning on homelab.** Versioning only archives "changes received *from other devices*" ([versioning](https://docs.syncthing.net/users/versioning.html)). homelab receives every change, so its `.stversions` holds the history. Turning it on for the laptops too is cheap.
- **Conflicts:** a file changed on two devices "will be marked as the conflicting file and thus be renamed" if it has the older modification time, to `<filename>.sync-conflict-<date>-<time>-<modifiedBy>.<ext>`. Conflict files then sync like normal files, so every device sees them ([syncing](https://docs.syncthing.net/users/syncing.html)). `maxConflicts` defaults to 10 ([config](https://docs.syncthing.net/users/config.html)).
- **Tailnet-only:** on every device, turn off `globalAnnounceEnabled`, `relaysEnabled` and `natEnabled`. On homelab, set `listenAddress` to `tcp://<tailnet IP>:22000`. On the laptops, give homelab's address as `tcp://<tailnet IP>:22000` ([config](https://docs.syncthing.net/users/config.html)). No `.stignore` patterns are needed, because the folder holds only Ludusavi's output ([ignoring](https://docs.syncthing.net/users/ignoring.html)).

### Compose outline on homelab (for the install skill)

As installed, the image follows `:2` instead of the pin, the folder mounts at `/saves`, and `STNOPORTPROBING=1` is added. See the [service page](../services/syncthing.md).

High level only, from [README-Docker.md](https://github.com/syncthing/syncthing/blob/main/README-Docker.md):

```yaml
services:
  syncthing:
    image: syncthing/syncthing:2.1.7          # pin; README example uses :latest
    container_name: syncthing
    hostname: homelab
    environment:
      - PUID=1000                             # default; matches the owner of the 4 TB disk folders
      - PGID=1000
      - STGUIADDRESS=                         # fall back to the config file: 127.0.0.1:8384
    volumes:
      - ./data:/var/syncthing                 # config + database, inside ~/docker so restic's docker snapshot has it
      - /mnt/hdd-4tb/media/games/saves/ludusavi:/var/syncthing/ludusavi
    network_mode: host                        # recommended upstream, for discovery and LAN speed
    restart: unless-stopped
    healthcheck:                              # as in the upstream example
      test: curl -fkLsS -m 2 127.0.0.1:8384/rest/noauth/health | grep -o --color=never OK || exit 1
```

- **GUI:** stays on `127.0.0.1:8384`. [Caddy](../services/caddy.md) serves it on a tailnet-only hostname, per [ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md). The image's GUI listens on `0.0.0.0:8384` unless `STGUIADDRESS` is unset, and an exposed GUI needs auth and TLS (README-Docker). The GUI password is a secret: write `<SYNCTHING_GUI_PASSWORD>` in the Playbook ([ADR 0001](../adr/0001-no-secrets-in-the-playbook.md)), with the real value in Vaultwarden (proposal). Behind Caddy it needs `header_up Host {upstream_hostport}` ([reverse proxy docs](https://docs.syncthing.net/users/reverseproxy.html)). Verified 2026-11-22: `sync.example.com` answers 200.
- **Firewall:** 22000/tcp+udp has to be allowed on the tailnet interface. ufw already allows all traffic on `tailscale0`, so no rule was needed (verified 2026-11-22).
- **Permissions:** Syncthing writes as uid 1000, the folders' owner. Nextcloud (uid 33) can read those files through `/mnt/games`, but not change them unless a shared group or `UMASK=002` is set (README-Docker). It shouldn't change them anyway. Treat `saves/ludusavi` as hands-off in Nextcloud, because a third writer there would only cause conflicts.
- **Backups:** `media/games/saves` is already in restic's `EXTRA_PATHS`, so the new subfolder (with `.stversions`) is covered with no change. The container stops with every stack at about 02:30 for 1–2 minutes ([restic](../services/restic.md)). That's harmless.

### Adding a new VN

Since 2026-11-22, [`tools/ludusavi-setup-games.ps1`](../../tools/ludusavi-setup-games.ps1) does steps 2, 4 and the first backup for every game in `C:\Games` ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)). By hand:

1. Install it from `media/games/setups` to `C:\Games\<Title>` on the laptop you're on. `getsetup` copies the setup over and checks it ([Syncthing § Getting a game's setup onto a laptop](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup)).
2. In the Ludusavi GUI, search the title and run a backup preview. If the save files show up, there's nothing to configure.
3. If not, add an entry to `C:\GameSaves\ludusavi\vn-manifest.yaml`. Use the [manifest format](https://github.com/mtkennerly/ludusavi-manifest#format) placeholders (`<base>`, `<winAppData>`, `<winDocuments>`, …). Find the save folder from the PCGamingWiki page or the engine table below.
4. Copy a wrapped shortcut, then change `--name` and the exe.
5. Play, quit, and check that a backup appeared under `C:\GameSaves\ludusavi\<Title>\`.
6. On the other laptop: install to the same path and make the same shortcut. The manifest entry arrives by itself. Keeping the `.lnk` files in the synced folder would save step 4, if install paths match (Unverified).

**Removing a VN** from one laptop, with its saves kept for a reinstall, is `removegame` ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)). It never deletes anything in `C:\GameSaves\ludusavi`: a delete there would reach every device.

### Switching from laptop A to laptop B

**The normal case:**
1. On A, quit the game. Ludusavi backs up into `C:\GameSaves\ludusavi`.
2. Syncthing sends the change to homelab a few seconds later (the file watcher batches changes, `fsWatcherDelayS`; [config](https://docs.syncthing.net/users/config.html)). Wait for SyncTrayzor to show it's synced before sleeping or shutting down A. On the Surface, where Syncthing runs from a boot task since 2026-11-26, the "Save sync status" shortcut shows it instead ([Syncthing § Two accounts on a laptop](../services/syncthing.md#two-accounts-on-a-laptop)).
3. On B, sign in. Syncthing connects to homelab over the tailnet and pulls A's backup.
4. On B, launch the wrapped shortcut. Ludusavi restores A's backup. It asks first only if B's live save is newer than that backup.
5. Play and quit. B backs up, and the backup syncs.

**If a step is forgotten:**

- **The game was started directly, not through the wrapped shortcut.** Nothing is restored or backed up. At the next wrapped launch on that laptop, the live save is newer than the latest backup, so `--ask-downgrade` stops and asks. Nothing is overwritten silently.
- **A was shut down before Syncthing had sent its backup**, or B's Syncthing wasn't running. B restores its own last backup, which equals its live save, so nothing changes. You play from older progress and B backs up. When A comes back online, both sides have changed the game's `mapping.yaml`. Syncthing keeps the newer one (B's) and renames A's to `mapping.sync-conflict-….yaml`. Both copies are on every device, SyncTrayzor raises a conflict alert, and homelab's `.stversions` keeps a copy. **Correction (2026-12-12, [incident](../incidents/2026-12-12-tsukihime-double-launch-diverged-backups.md)):** A's backup files don't stay. If they reach B before A's `mapping.yaml` does, B's Ludusavi deletes the folder it doesn't list at its next session, and the deletion syncs everywhere. Only homelab's `.stversions` keeps them (365 days). "Up to Date" doesn't guard against this when A's `mapping.yaml` change was never scanned: A then reports homelab Up to Date.
- **Both diverged, which is the same case.** To get A's line back, save B's `mapping.yaml` aside, put the conflict copy in its place, bring A's backup folder back from homelab's `.stversions` if B's Ludusavi deleted it ([Restoring an older game save](../runbooks/restoring-an-older-game-save.md), Fix step 4), and restore with `ludusavi backups` / `restore --backup <id>` ([CLI help](https://github.com/mtkennerly/ludusavi/blob/master/docs/cli.md)). B's progress stays in its own backup. This is manual. Upstream knows: divergent backups mean "you either have to choose one set … or manually edit mapping.yaml". A proposal to split `mapping.yaml` per backup has been open since 2024-04-19 ([#335](https://github.com/mtkennerly/ludusavi/issues/335)).
- **Optional hardening (not written, Unverified):** a small pre-launch check in the shortcut that waits until homelab shows as connected and the folder shows 100% complete. Syncthing's REST API has `/rest/db/completion` for that ([docs](https://docs.syncthing.net/rest/db-completion-get.html)). Without a known-connected peer, "100%" can mean "nothing heard yet".

## The runner-up: Ludusavi + Nextcloud desktop client

Everything about Ludusavi is the same. Only the sync layer changes.

- **Install:** Nextcloud desktop (v34.0.7, 2026-11-12) on both laptops. In the client, add a folder sync connection from `C:\GameSaves\ludusavi` to a `saves/ludusavi` folder inside the games External storage. The button is "Add Folder Sync Connection" ([usage docs](https://docs.nextcloud.com/server/stable/user_manual/en/desktop/usage.html)). Turn virtual files off for it, so every backup is a real local file. The client logs in with Login Flow, which uses an app password, as 2FA requires ([Nextcloud](../services/nextcloud.md)). Nothing new on homelab.
- **Sync timing:** the client polls the server every 30 s by default, and forces a full sync every 2 h ([configfile.cpp](https://github.com/nextcloud/desktop/blob/master/src/libsync/configfile.cpp)).
- **Conflicts:** a file changed on both sides between syncs is kept locally as `name (conflicted copy <date> <time>).ext`. The server's version takes the original name, and the conflict file "is not uploaded to the server" by default ([conflicts](https://docs.nextcloud.com/server/stable/user_manual/en/desktop/conflicts.html)). So, unlike Syncthing, only the laptop that made the conflicting change sees it.
- **Versions:** the server's versions backend accepts every storage type ([`useBackendForStorage` returns true](https://github.com/nextcloud/server/blob/master/apps/files_versions/lib/Versions/LegacyVersionsBackend.php)). Forum users report no versions on local External storage, though ([2017](https://help.nextcloud.com/t/versions-app-support-for-file-versions-on-local-external-storage/13689), [2021](https://help.nextcloud.com/t/file-versions-on-external-storages/112466)). Unverified for this instance: upload a file twice to `/mnt/games` and look for a version.
- **Write access:** Nextcloud must be able to write to `media/games/saves` as uid 33. That has failed before on External storage ([2026-08-23](../incidents/2026-08-23-nextcloud-external-storage-read-only.md), [2026-09-30](../incidents/2026-09-30-nextcloud-cant-move-or-delete-files.md)). Its current state is Unverified.
- **The switching walk-through** is the same as above. A forgotten or interrupted sync shows up as a local conflicted copy on the laptop that was behind, and only there.
- **Why second:** no new service, but conflicts stay local, versioning is uncertain, and sync depends on a service with two stale-lock incidents ([2026-09-28](../incidents/2026-09-28-nextcloud-scan-blocked-by-stale-lock.md), [2026-10-04](../incidents/2026-10-04-nextcloud-scan-blocked-by-stale-lock-again.md)).

## Other candidates

**C. Ludusavi's rclone cloud sync.** Ludusavi drives rclone, and has a WebDAV setup with a Nextcloud vendor option ([cloud backup](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/cloud-backup.md), [cloud.rs](https://github.com/mtkennerly/ludusavi/blob/master/src/cloud.rs)). The remote would be `https://drive.example.com/remote.php/dav/files/<USER>/` plus the games mount ([WebDAV docs](https://docs.nextcloud.com/server/stable/user_manual/en/files/access_webdav.html)), with `<WEBDAV_APP_PASSWORD>` in rclone's config on each laptop. The real value comes from Nextcloud's Security settings. The mount's name in Nextcloud is Unverified. rclone is v1.76.0 (2026-11-06).
- How it behaves: before a backup or restore, Ludusavi previews an rclone sync. **Any difference counts as a conflict** ([cli.rs](https://github.com/mtkennerly/ludusavi/blob/master/src/cli.rs)). With `--force`, the conflict is ignored, and after the backup nothing is uploaded. With `--no-force-cloud-conflict`, it asks for upload or download. The message is only "Your local and cloud backups are in conflict. Perform an upload or download to resolve this" ([en-US.ftl](https://github.com/mtkennerly/ludusavi/blob/master/lang/en-US.ftl)). `cloud upload` overwrites "any existing cloud backups" ([CLI help](https://github.com/mtkennerly/ludusavi/blob/master/docs/cli.md)).
- So every machine switch prompts once, the right answer is "download", and a wrong click on B replaces A's newer backups on the server. Restic and A's local copy are the only nets.
- An SFTP remote straight into `media/games/saves` would skip Nextcloud and its locking. It would put an SSH key on each laptop instead.

**D/E. Syncing the live save folders directly** (Syncthing or the Nextcloud client, no Ludusavi). Fully automatic, with the same conflict-copy behaviour per file. But each game needs its folder found and added on every device. Install-folder saves differ per game, and registry saves (Unity's PlayerPrefs, some Nitroplus and AGES titles) can't be synced at all. A conflict also leaves the game silently using whichever file has the newer mtime, until someone notices the conflict copy.

**Game Backup Monitor** (GPL-3.0, since 2015, v1.4.5 on 2026-06-30, 290 stars). It detects games by process name and backs up on exit with 7-Zip ([README](https://github.com/MikeMaximus/gbm)). Several computers share one backup folder, and "Automatically restore new backups" applies a new backup when the game's save folder exists. The manual doesn't say it compares against a newer local save. It uses its own list and can import Ludusavi entries, which are "untested" ([manual](https://mikemaximus.github.io/gbm-web/manual.html)). Its draw is that no shortcut needs wrapping. It ranks below Ludusavi on criterion 1.

**Hoard** (AGPL-3.0, created 2026-05-03, v1.3.0 on 2026-10-25, 225 stars, 904 of the commits by one author). It's a self-hosted server (`ghcr.io/rleeon/hoard`) plus a desktop agent. It versions every save, finds games from the Ludusavi manifest and the registry, and says "Nothing is ever silently overwritten" ([README](https://github.com/rleeon/hoard), [EXPLAINING](https://github.com/rleeon/hoard/blob/main/EXPLAINING.md)). The server rejects a push that has fallen behind. But the changelog lists fixes for real save loss, such as "Global Sync can no longer clobber an in-progress save (real data loss)" in 1.0.1 (2026-07-09) ([CHANGELOG](https://github.com/rleeon/hoard/blob/main/CHANGELOG.md)). Saves are stored as deduplicated blobs plus a database, not as plain files ([self-host guide](https://github.com/rleeon/hoard/blob/main/SELF-HOST_GUIDE.md)). It's worth a look again in a year.

**OpenSave** (MIT, created 2026-05-25, v2.4.1 on 2026-10-02, 266 stars, 2 contributors). It syncs saves directly between devices, with snapshots, detects divergence "by sync lineage, not wall-clock timestamps", uses the Ludusavi manifest, and can mirror to WebDAV for hand-off when the other device is off ([README](https://github.com/Liquid-co/OpenSave)). It's young, and it keeps its own snapshot format. Watch it.

**SaveState** (GPL-3.0, v3.3 on 2026-11-17, 531 stars, one author, "Code PRs are not accepted"). It's a backup/restore GUI with optional WebDAV/SMB/Git cloud sync ([README](https://github.com/Matteo842/SaveState)). Its conflict behaviour isn't documented in the README, and it's manual by default.

**GameVault:** cloud saves are a GameVault+ feature built on Ludusavi, uploaded after a minute of play ([docs](https://gamevau.lt/docs/gamevault-plus/cloud-saves)). It's a paid tier of a game-library server, and the docs don't describe conflict handling. Not a fit.

**RomM:** its "saves and states" sync with conflict resolution is for emulated ROMs ([README](https://github.com/rommapp/romm)). It doesn't cover PC games.

**Manual copying** (baseline): copy the save folder to `media/games/saves` over SFTP or Nextcloud. It has no detection and depends entirely on memory.

## Launchers: Playnite, GOG Galaxy, Heroic

- **Playnite** (MIT, 10.65 on 2026-11-19, 14 565 stars). The official **Ludusavi Playnite** plugin is v0.18.2 (2026-06-01), 322 stars, 9 open, last push 2026-06-01 ([repo](https://github.com/mtkennerly/ludusavi-playnite)). It backs up after play by default, and asks first unless the game has a tag. Restore before play is off by default ([settings](https://github.com/mtkennerly/ludusavi-playnite/blob/master/src/LudusaviPlayniteSettings.cs)). Its restore runs `restore --force` with no `--ask-downgrade` ([Cli.cs](https://github.com/mtkennerly/ludusavi-playnite/blob/master/src/Cli.cs)). After a crash before the backup, the next launch would restore the older backup over the newer live save.
- Playnite's **global game scripts** can do it properly instead. These are PowerShell 5.1 Pre/Exit scripts for every game. "Game startup is automatically cancelled if the starting script fails with an exception" ([scripting overview](https://api.playnite.link/docs/manual/features/scriptingSupport/scriptingSupportOverview.html)). Ludusavi's docs give `restore --force "$game"` and `backup --force "$game"` ([launch wrapping](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/game-launch-wrapping.md)). Adding `--ask-downgrade --gui` keeps the protection. Unverified: how `$game` turns into the title, and title mismatches, which the plugin handles by normalising and the scripts don't.
- Verdict: Playnite adds no automation the wrapped shortcuts lack. It's worth adopting only for its library UI.
- **GOG Galaxy:** every GOG visual novel sampled has Galaxy cloud saves on PCGamingWiki: Saya no Uta, Muramasa, Fata Morgana, Higurashi Ch.1, Umineko, Chaos;Head NoAH, Chaos;Child, Eden\*, Rance 01, Evenicle, Sabbat of the Witch, Senren\*Banka, Kindred Spirits, Heart of the Woods (PCGamingWiki API, 2026-11-22). The quota is 200 MB per game since 2024-09-01 ([PCGamingWiki: GOG Galaxy](https://www.pcgamingwiki.com/wiki/GOG_Galaxy)). It's closed source and GOG's cloud, so it fails must-haves 2 and 3. It doesn't cover JAST. Unverified: that it syncs only when the game is launched from Galaxy, and whether games installed from offline installers can be imported into Galaxy. If both are used, restoring the same game from two tools at launch invites a race.
- **Heroic:** a GOG/Epic/Amazon launcher. Ludusavi can wrap it and read its roots ([roots](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/roots.md)). It adds nothing for offline-installer and JAST games on Windows.

## Where VN engines keep saves on Windows

What matters is whether the save is in the install folder (per machine, so Ludusavi needs the root and identical paths), in AppData or Documents (found automatically), or in the registry (only Ludusavi and Hoard copy it).

| Engine | Where | Evidence |
|---|---|---|
| **Ren'Py** | `%APPDATA%\RenPy\<save_directory>` **and** `<game>\game\saves`; Ren'Py writes to both and loads "the newest file found for the given slotname" | [config docs](https://www.renpy.org/doc/html/config.html); [savelocation.py](https://github.com/renpy/renpy/blob/master/renpy/savelocation.py) (`MultiLocation`, `init()`) |
| **KiriKiri 2 / KiriKiri Z** | Default `-datapath` is `$(exepath)\savedata`, the install folder. Publishers often move it to AppData | [PCGamingWiki: KiriKiri](https://www.pcgamingwiki.com/wiki/Engine:KiriKiri). Install folder: Kara no Shojo `savedata`, Sabbat of the Witch `SavesDir`. AppData: Fata Morgana `MangaGamer\…`, Senren\*Banka `YuzuSoft\SenrenBanka` |
| **Unity** | `%USERPROFILE%\AppData\LocalLow\<company>\<product>`, plus PlayerPrefs in `HKCU\Software\<company>\<product>` | [persistentDataPath](https://docs.unity.com/en-us/engine/current/script-reference/unityengine/application/persistentdatapath), [PlayerPrefs](https://docs.unity.com/en-us/engine/current/script-reference/unityengine/playerprefs). The Higurashi entries list AppData and a registry key |
| **NScripter / ONScripter** | Install folder | Umineko `saves`/`mysav`, Narcissu `saves`, Tsukihime (game folder) (PCGamingWiki) |
| **SiglusEngine** | Install folder | Clannad `SAVEDATA`, Harmonia `SAVEDATA`, Rewrite+ `savedata_en`, Planetarian HD (PCGamingWiki) |
| **RealLive** | Install folder | Clannad Side Stories and Planetarian (Reverie) `SAVEDATA` (PCGamingWiki) |
| **Artemis** | Install folder in the one example found | Amnesia: Memories `savedata\saveg.dat` (PCGamingWiki). One title isn't a rule (Unverified in general) |
| **Nitroplus titles** | `%APPDATA%\Nitroplus\<game>` | Saya no Uta, Muramasa, Chaos;Head, Steins;Gate (manifest) |
| **MAGES. engine** | `Documents\My Games\…` | Chaos;Child, Chaos;Head NoAH (PCGamingWiki) |
| **AliceSoft** | `Documents\AliceSoft\…`, older titles in the install folder | Rance 01 and Evenicle in Documents, Rance 02 in the install folder (manifest) |

Install-folder saves are common in VNs: KiriKiri by default, NScripter, Siglus, RealLive. So the `C:\Games` root and identical install paths are a real requirement.

## Ludusavi manifest coverage of VNs

The manifest is compiled from PCGamingWiki, plus Steam's API for install folder names ([manifest README](https://github.com/mtkennerly/ludusavi-manifest)). The `data` branch was last updated 2026-11-22T13:51Z. It has 53 569 entries, of which 23 267 have at least one save, config or registry path, and 5 620 have a GOG ID (4 872 of those with paths) (counted from `manifest.yaml`, 2026-11-22).

Spot checks (Windows paths only; "GOG" means the entry has a GOG ID):

| Title | Covered? | Where |
|---|---|---|
| Saya no Uta ~ The Song of Saya (GOG) | yes | `<winAppData>/Nitroplus/saya_en` |
| Full Metal Daemon Muramasa (GOG) | yes | `<winAppData>/Nitroplus/Muramasa/…` |
| Steins;Gate | yes, any store | `<winAppData>/Nitroplus/STEINS;GATE` |
| Fate/Stay Night (original) | yes | `<base>/savedata` (install folder) |
| Fate/Stay Night (Realta Nua) | yes | `<winDocuments>/faterealtanua_savedata` |
| The House in Fata Morgana (GOG) | yes | `<winAppData>/Mangagamer/The House in Fata Morgana` |
| Higurashi Ch.1 (GOG) | yes | `<winAppData>/Mangagamer/higurashi01` + registry key |
| Umineko Question Arcs (GOG) | yes | `<base>/saves`, `<base>/mysav` |
| Chaos;Head NoAH (GOG) | yes, GOG-specific paths | `<winDocuments>/My Games/Mages Inc/CHAOS;HEAD NOAH/…` |
| Kara no Shojo | yes | `<base>/savedata/*.*` |
| Hello Lady! | yes | `<base>/savedata` |
| Tokyo Necro (GOG) | paths tagged `store: steam` only | `<winAppData>/Nitroplus/TOKYONECRO_en` |
| Little Busters! | **no non-Steam path** (Steam userdata only) | needs a custom entry |
| Shiny Days, School Days, Sumaga, G-senjou no Maou, Butterfly Soup | **no entry** | needs a custom entry |

- Store tags: the manifest allows tools to "check possible save data locations even if the entry has inapplicable constraints" ([manifest README](https://github.com/mtkennerly/ludusavi-manifest#format)). Ludusavi's scan doesn't appear to filter file paths by store ([scan.rs](https://github.com/mtkennerly/ludusavi/blob/master/src/scan.rs)), so Tokyo Necro's tagged path should still be found. Unverified until a backup preview runs on a laptop.
- **A custom entry** goes in the shared secondary manifest, or in the GUI's "custom games" screen. Its name overrides a manifest entry with the same name. It takes globs and the manifest placeholders. "Installed name" is the install folder's name under a root, when it differs from the title ([custom games](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/custom-games.md)). Missing data is best fixed on PCGamingWiki, which flows into the manifest ([README](https://github.com/mtkennerly/ludusavi#features)).

## The Surface's Linux side

Out of scope. Ludusavi runs on Linux, but it "does not automatically support backing up on one OS and restoring on another". An experimental Windows ↔ Wine path translation is in the unreleased changes ([transfer between OSes](https://github.com/mtkennerly/ludusavi/blob/master/docs/help/transfer-between-operating-systems.md), [changelog](https://github.com/mtkennerly/ludusavi/blob/master/CHANGELOG.md)). Syncthing would run there too, at no cost.

## Open questions and Unverified

- ~~Whether the Windows user names on the HP Omen and the Surface match~~: both are `alice` (Q18), and the Omen's backups restored on the Surface without redirects (2026-11-22).
- ~~What the existing 1.1 GB in `media/games/saves` is~~: per-game folders from before, mostly non-VN games (ArmoredCore6, EldenRing, Falcom, Team Cherry and others; listed 2026-11-22). The new data is in `ludusavi/`, and the archive is left alone.
- Whether Nextcloud can write to `media/games/saves` as uid 33, and the games mount's name in Nextcloud (runner-up and option C).
- Whether Nextcloud keeps versions for files on this External storage (runner-up).
- ~~The ufw rules for 22000 and the Host header behind Caddy~~: both settled at the install (2026-11-22).
- Whether Ludusavi finds store-tagged paths (Tokyo Necro) for non-Steam copies. Run `ludusavi backup --preview "<title>"`.
- Wrapped shortcuts: ~~whether a console window flashes~~ (it does: a console window opens with each wrapped launch, 2026-11-22). ~~The working directory~~: with "Start in" set to the game folder, Hentai Prison ran and its install-folder saves were backed up (2026-11-22). Still open: games whose exe is only a launcher.
- Whether the zip format reduces sync conflicts compared with the simple format.
- The pre-launch "wait for Syncthing" check: not written and not tested.
- GOG Galaxy: that it syncs only when the game is launched from Galaxy, and importing offline installs into it.
- Playnite scripts: how `$game` becomes the Ludusavi title.
- Artemis: only one example title was found.
- Hoard, OpenSave, SaveState and GBM: claims are from their own READMEs and manuals, and none was tried.

## Brief

1. **What has to sync?** Saves, and settings where kept separately, for DRM-free visual novels from GOG and JAST (installers only, no Steam-style cloud), plus other non-Steam PC games, so play can continue on another machine. Installs stay per machine, from `media/games/setups`. Only saves and settings sync.
2. **Which devices?** Windows on an HP Omen laptop, and Windows on a Surface (planned dual-boot). Windows ↔ Windows only.
3. **The Surface's Linux side?** Out of scope, unless a tool supports it for free.
4. **How is it used?** One machine at a time, and the game is closed before switching. Conflict safety is still a must.
5. **Launcher?** Plain desktop and Start-menu shortcuts today. Open to Playnite (or GOG Galaxy) if that's what makes syncing automatic. Weigh it.
6. **Network?** Tailnet-only is enough. Every Windows install joins the tailnet, and off-tailnet sync isn't needed.
7. **Server side?** "No new service" (clients writing to Nextcloud WebDAV, or to the folder over SSH/SFTP) is allowed, and so is a new container on homelab (for example Syncthing). On a tie, fewer moving parts wins.
8. **Dealbreaker: overwriting?** Never silently overwrite a newer save with an older one. The setup must detect divergence or keep versions.
9. **Dealbreaker: where the data ends up?** In `media/games/saves` on homelab, so restic keeps covering it.
10. **Dealbreaker: where it's stored?** Open source and self-hosted. No third-party cloud as the store; mention those only for comparison.
11. **Nice-to-haves?** Automatic detection of save locations (for example Ludusavi's PCGamingWiki manifest), so a new VN needs little or no setup. Versioning or history. Per-game opt-in.
12. **Criteria, in weight order?** (1) Conflict safety, (2) automatic, with nothing to remember before or after playing, (3) effort to add a new VN, (4) fits Windows ↔ Windows, (5) upkeep and resources on homelab.
13. **Candidates?**
    - Ludusavi: its rclone cloud sync to Nextcloud WebDAV, backup to a Syncthing- or Nextcloud-synced folder, its restore/backup CLI, and how it detects conflicts.
    - Syncthing on Windows: official vs community wrappers and their maintenance, file versioning, conflict files, ignore patterns, and a container on homelab (uid and permissions vs Nextcloud's www-data).
    - The Nextcloud desktop client: virtual files, conflicts, syncing folders outside its root, and versions on External storage.
    - Launchers: Playnite (game scripts, the Ludusavi plugin), GOG Galaxy (as a complement), and Heroic only if relevant.
    - Manual copying as a baseline, plus anything else found.
14. **VN specifics?** Where common VN engines keep saves on Windows (install folder, AppData, Documents or registry). Whether Ludusavi's manifest covers typical GOG and JAST VNs, spot-checked on real titles. How to add a custom entry when a title isn't covered. Install-folder saves matter because installs are per machine.
15. **Done when?** One recommended setup and a runner-up, each with what to install where, the steps to add a new VN, and a walk-through of switching from machine A to machine B (including a forgotten step, or both machines diverging). If the pick needs a new service on homelab, say so (a separate install skill would set it up later) and sketch the compose file only at a high level, citing upstream docs.

Decided after the findings (2026-11-22):

16. **Which setup?** The recommendation: Ludusavi on both laptops, with Syncthing syncing its backup folder, and a new Syncthing container on homelab. Conflict safety outweighs the cost of one new service.
17. **Install paths?** Every game goes to `C:\Games\<Title>`, the same path on both laptops.
18. **Windows user name?** The Surface's Windows account gets the same name as the Omen's, so no Ludusavi redirects are needed.
19. **Launcher?** Plain shortcuts, each wrapped with `ludusavi wrap --force --ask-downgrade --gui`. No Playnite or its plugin for now. If Playnite comes later for its library view, use global scripts with `--ask-downgrade`, not the plugin.
20. **GOG Galaxy cloud?** Skipped, so two tools never restore the same game.
21. **The existing 1.1 GB in `media/games/saves`?** It stays untouched, as an archive. The new data goes in `saves/ludusavi/`. When a VN is first set up, its old save, if there is one, is copied into the live location once, and Ludusavi takes over from there.
22. **The pre-launch "wait for Syncthing" check?** Not written. A shutdown before sync finishes is caught by conflict copies and server versions. If that keeps happening, the check becomes a follow-up.
23. **More research?** None. The remaining Unverified items are checked during the install: the firewall rule for 22000, the Caddy Host header, whether a console window flashes on wrapped shortcuts, and the Tokyo Necro path.
