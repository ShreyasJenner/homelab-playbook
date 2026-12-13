# Syncthing

```
Status:     live (since 2026-11-22; the Omen and the Surface both paired)
Host:       homelab
Exposure:   tailnet-only (host network: the GUI binds 127.0.0.1:8384 behind Caddy; the sync port *:22000
            is filtered by ufw, which only lets it in on tailscale0)
URL:        https://sync.example.com
Config:     ~/docker/syncthing/ (docker-compose.yml; data/ → /var/syncthing, with config.xml in data/config/)
Depends on: the 4 TB HDD (/mnt/hdd-4tb/media/games/saves/ludusavi → /saves); Tailscale; Caddy (GUI route)
Per-User:   no; one GUI login, used only by ShreyasJenner
Verified:   2026-11-22; 2026-11-26 (the Surface's boot task after a reboot); 2026-12-02 (RimWorld's backups on the Surface); 2026-12-04 (removegame tests and RimWorld 1.6 on the Surface); 2026-12-06 (the Omen: boot task with a reduced token after a reboot, `guest` set up, RimWorld in it); 2026-12-07 (the Omen's boot task re-registered from `guest` with `-User alice`); 2026-12-10 (the Omen: `guest` can't read alice's profile, and its Ludusavi redirect still works); 2026-12-12 (homelab on v2.2.0, both laptops connected and syncing; Tsukihime wrapped in its own Firefox profile on the Surface)
```

## What it's for

Game saves follow the user between the two Windows laptops: the HP Omen, and the Surface (Windows since 2026-11-22, `laptop-3`; paired the same day, follow-up 53). [Ludusavi](https://github.com/mtkennerly/ludusavi) runs on each laptop. It restores a game's saves before each launch and backs them up into `C:\GameSaves\ludusavi` when the game exits. Syncthing keeps that folder the same on both laptops and on homelab. homelab is the always-on peer, because only one laptop is on at a time. It keeps staggered file versions, and its copy sits in `media/games/saves`, which restic backs up every night.

### How a save moves between laptops

Two programs on each laptop share the work:
- **Ludusavi** knows where each game keeps its saves. It copies them into one backup folder, `C:\GameSaves\ludusavi`, and back out again.
- **Syncthing** keeps that one folder the same on every device. On the Omen it runs inside SyncTrayzor. On the Surface it starts at boot from a scheduled task, so it runs whichever Windows account is signed in ([Two accounts on a laptop](#two-accounts-on-a-laptop)).

homelab is the always-on peer in the middle, so the two laptops never need to be on at the same time:

```
 Omen                          homelab                       Surface
 C:\Games\<Title>\<saves>      (always on)                         C:\Games\<Title>\<saves>
        │  ▲                                                               ▲  │
  backup│  │restore  (Ludusavi)                                 (Ludusavi) │  │backup
        ▼  │                                                               │  ▼
 C:\GameSaves\ludusavi ◄─ Syncthing ─► media/games/saves/ludusavi ◄─ Syncthing ─► C:\GameSaves\ludusavi
                                       (+ .stversions, + restic nightly)
```

Double-clicking a game's wrapped shortcut does four things:
1. Ludusavi **restores** the newest backup from `C:\GameSaves\ludusavi` into the game's save location. If the live save is newer than that backup, it asks first (`--ask-downgrade`) and doesn't overwrite it.
2. The game runs, with a console window behind it.
3. When the game quits, Ludusavi **backs up** the saves into `C:\GameSaves\ludusavi`.
4. Syncthing sends the new files to homelab within seconds. The other laptop pulls them from there the next time it's online.

**What is synced:** only `C:\GameSaves\ludusavi`. That folder holds Ludusavi's backups of each game's save files, one `mapping.yaml` index per game, and the shared `vn-manifest.yaml`. For Hentai Prison that's about 2 MB, not the 6.6 GB game.

**What isn't synced:**
- **The game installs.** Each laptop has its own copy, installed by hand to the same `C:\Games\<Title>`.
- **The live save folders.** Ludusavi copies them in and out at launch and quit, and that step is what lets it catch an older save about to replace a newer one.

**Two rules:**
- **Always start a game from its wrapped shortcut.** A game started any other way is neither restored nor backed up ([2026-11-22](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)).
- **Before switching laptops, quit the game and wait until homelab shows as Up to Date**: in SyncTrayzor on the Omen, or in the Public Desktop's "Save sync status" shortcut (the local GUI) on the Surface. Only then shut the laptop down.

A game is synced only once it has been set up: it's in `C:\Games`, Ludusavi finds its saves (from its manifest or an entry in `vn-manifest.yaml`), and it has a wrapped shortcut. The steps are in the [research note](../research/game-save-sync.md#adding-a-new-vn). A forgotten step or two diverged laptops end up as conflict copies, explained in its [switching section](../research/game-save-sync.md#switching-from-laptop-a-to-laptop-b).

## Why this one

Researched on 2026-11-22: [Research: game save sync](../research/game-save-sync.md).
- GOG and JAST sell visual novels as plain installers, with no Steam-style cloud saves.
- Syncthing won over the Nextcloud desktop client on conflict safety. A Syncthing conflict copy reaches every device, and the server keeps versions. A Nextcloud conflict copy stays on the laptop that made it, and it's unclear whether Nextcloud keeps versions on External storage.
- Ludusavi's own rclone sync was ranked third. It asks "upload or download?" at every machine switch without saying which side is newer.
- Playnite's Ludusavi plugin and GOG Galaxy's cloud saves were left out. The plugin restores without `--ask-downgrade`. Galaxy and Ludusavi would race each other to restore the same game.

## How it's set up

- **Image:** `syncthing/syncthing:2`. That tag was the same image as `2.1.7` on 2026-11-22. It follows the 2.x line so the server keeps pace with the laptops' SyncTrayzor. The container is `syncthing`, with `hostname: homelab`, which is the device name the laptops see. The image is built `[noupgrade]`, so updates come from `stacks.sh update`. Its Dockerfile has a `HEALTHCHECK` on `/rest/noauth/health`, and the compose file doesn't repeat it. Sources: [README-Docker](https://github.com/syncthing/syncthing/blob/main/README-Docker.md), [Dockerfile](https://github.com/syncthing/syncthing/blob/main/Dockerfile). **v2.2.0 since 2026-12-12** (follow-up 110). It fixes a bug that let a trusted device request data from a folder it isn't shared on ([release notes](https://github.com/syncthing/syncthing/releases/tag/v2.2.0)). After the update both laptops reconnected, a test file reached both, and `ludusavi` was idle with no errors.
  - **To go back to 2.1.7:** stop the stack, put `data.bak-20261212` (the copy of `data/` from just before) back as `data/`, and pin `syncthing/syncthing:2.1.7`.
  - **Noise at startup:** `ERR Failed to open browser (… "xdg-open": executable file not found …)`. v2.2.0 tries to open the GUI in a browser, and the container has none. It's harmless, and an open upstream bug ([10988](https://github.com/syncthing/syncthing/issues/10988)). `STNOBROWSER=1` should silence it (not tried).
- **Environment:**
  - `PUID=1000`/`PGID=1000`: `alice`, who owns the 4 TB disk's folders.
  - `STGUIADDRESS=` (empty): the image's default is `0.0.0.0:8384`. Empty makes the GUI fall back to the config file's `127.0.0.1:8384`.
  - `STNOPORTPROBING=1`: Syncthing takes 8384 and 22000 instead of moving to a free port without saying so.
  - There's no `.env`.
- **Volumes:**
  - `./data → /var/syncthing`: HOME. The config, keys and database are in `data/config/`.
  - `/mnt/hdd-4tb/media/games/saves/ludusavi → /saves`: the one folder to sync. It's mounted outside `/var/syncthing` so Docker leaves no root-owned mount point in `data/`. Both folders were created by `alice` before the first start.
- **Network:** `network_mode: host`, as upstream recommends.
  - The listeners are `127.0.0.1:8384` (GUI) and `*:22000` (TCP and QUIC), checked with `ss` on 2026-11-22.
  - ufw's default deny plus "all traffic on `tailscale0`" means 22000 answers on the tailnet only, not on the home LAN. A host-network port isn't Docker-published, so ufw does filter it ([homelab: Firewall](../hosts/homelab.md#firewall-ufw)).
  - The listen address was left at `default`. It wasn't bound to the tailnet address, so it still works if Tailscale comes up after Docker at boot.
- **Connection options**, set with `syncthing cli config options <name> set false` on 2026-11-22:
  - `global-ann-enabled`, `local-ann-enabled`, `relays-enabled`, `natenabled` and `announce-lanaddresses` are all off. Local discovery's port 21027 closed after the restart.
  - So homelab never reaches Syncthing's discovery servers or relays. Each laptop has to add homelab by address, as `tcp://homelab.tail0000.ts.net:22000` or `tcp://192.0.2.10:22000`. homelab can leave each laptop's address at `dynamic`, because the laptops dial in.
  - The CLI has no `get` for list options such as `raw-listen-addresses`. Read those with `grep -o '<listenAddress>[^<]*' data/config/config.xml`.
- **GUI login:** user and password set in the GUI on 2026-11-22 (user). The password is `<SYNCTHING_GUI_PASSWORD>`. Its real value is in Vaultwarden, and only its hash is in `config.xml`. `config.xml` also holds the API key, so filter it with `grep -o` for the one tag you need and never print it whole.
- **Device ID** of homelab: `AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA`. It isn't a secret: a device can only connect once the other side has accepted it.
- **Devices** (verified 2026-11-22, follow-up 52):
  - `omen`: the Omen's Windows (`desktop-pc`, `192.0.2.11`), ID `BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB`. On homelab its address is `dynamic`, and it dials in from its own port 22000 (`"connected": true`, client `v2.2.0` on 2026-12-12). The extra connections from high ports are Syncthing v2's parallel connections.
  - `surface`: the Surface's Windows (`laptop-3`, `192.0.2.12`), ID `CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC`. Added on 2026-11-22 (follow-up 53) with `syncthing cli config devices add --device-id … --name surface`, address `dynamic`. It dials in from its port 22000 (`"connected": true`, client `v2.2.0` on 2026-12-12). The backup from before is `config.xml.bak-20261122-53`.
- **Folders:** one, `ludusavi` (label and ID), path `/saves`, type `sendreceive`, staggered versioning with `maxAge` `31536000` (365 days, upstream's default), shared with `omen` and `surface` (verified 2026-11-22; `surface` added with `syncthing cli config folders ludusavi devices add --device-id …`). Versions go to `/saves/.stversions`. On the first day it kept the replaced `vn-manifest.yaml` and `Hentai Prison/mapping.yaml` there. The laptops have no versioning, because homelab keeps the history.
- **Caddy:** `@sync host sync.example.com` → `reverse_proxy localhost:8384 { header_up Host {upstream_hostport} }`. Syncthing only accepts a localhost `Host` header while its GUI is bound to localhost, and the header rewrite satisfies that check, as in upstream's [reverse proxy docs](https://docs.syncthing.net/users/reverseproxy.html) and the [`gui.insecureSkipHostcheck`](https://docs.syncthing.net/users/config.html) entry. `curl -sI https://sync.example.com` gave `HTTP/2 200` on 2026-11-22.
- **Homepage:** a tile in instance a, under Management & Development, with `siteMonitor: http://localhost:8384/rest/noauth/health`.
- **Uptime Kuma:** an HTTP monitor on `http://localhost:8384/rest/noauth/health` with "Kuma Alert" ticked (user, 2026-11-22).
- **In `DEFAULT_STACKS`**, after `homepage`. Restic backs up `~/docker/syncthing` with the stack stopped, and `media/games/saves` (which includes `ludusavi/` and its `.stversions/`) as a media path. The nightly stop is harmless: the laptops catch up when it's back.
- **Leave `saves/ludusavi` alone in Nextcloud.** Nextcloud shows `media/games` at `/mnt/games`. A third writer in that folder would only make conflicts.
- **The rest of `media/games/saves`** is an archive of per-game folders from before (ArmoredCore6, EldenRing, Falcom, Team Cherry and others, listed 2026-11-22). Syncthing doesn't touch it. When a game is first set up on a laptop, its old save is copied into the live location once, and Ludusavi takes over from there.

### Day-to-day commands

```bash
curl -s http://127.0.0.1:8384/rest/noauth/health                # {"status": "OK"}
sudo docker exec syncthing syncthing cli show connections | grep -E '"connected"|"address"'
sudo docker exec syncthing syncthing cli config folders list
find /mnt/hdd-4tb/media/games/saves/ludusavi -name '*.sync-conflict-*'   # conflict copies
```

### On the laptops

Each laptop gets:
- **Ludusavi**, with backup and restore path `C:\GameSaves\ludusavi`, an "Other" root `C:\Games`, and a secondary manifest at `C:\GameSaves\ludusavi\vn-manifest.yaml`.
- **SyncTrayzor v2** (GermanCoding's fork), for Syncthing. On both laptops, only its bundled `syncthing.exe` is still used, by a boot task (the Surface since 2026-11-26, the Omen since 2026-12-06).
- **Tailscale.**

Every game is installed to `C:\Games\<Title>`, the same path on both laptops. Backups record profile paths as `C:\Users\alice\…`, alice's, on both laptops. A second account reaches them through a redirect ([below](#two-accounts-on-a-laptop)). Each game's shortcut runs `ludusavi wrap --name "<title>" --force --ask-downgrade --gui -- "C:\Games\<Title>\<game>.exe"`. The steps for adding a VN and for switching laptops are in the [research note](../research/game-save-sync.md#adding-a-new-vn). Both laptops are set up (the Omen in follow-up 52, the Surface in 53).

**Usage reporting is off on every device**, as are discovery, relays and NAT traversal: `urAccepted` is `-1`. On 2026-11-22 it was found on (`3`) on all three ([incident](../incidents/2026-11-22-syncthing-usage-reporting-on.md)). On a new device, check it in the GUI under Settings → General, or read `<urAccepted>` from `config.xml` with a filter (`grep -o` / `Select-String`).

### Two accounts on a laptop

Each laptop has two Windows accounts: `alice` (bob) for visual novels, and ShreyasJenner's account for dev work and its games. That's `guest` on the Omen and `ShreyasJenner` (full name "Shreyas Jenner", since 2026-11-26, follow-up 72) on the Surface. Each game is played from one account only. RimWorld is ShreyasJenner's, and the VNs are alice's. Set up on the Surface on 2026-11-26 (follow-up 72) and on the Omen on 2026-12-06 (follow-up 66).
- **Shared by both accounts:** `C:\Tools\ludusavi`, `C:\Games` and `C:\GameSaves\ludusavi`. The last two give Authenticated Users Modify, so each account's Ludusavi can read and write the other's backups. Saves kept in an install folder are shared too.
- **One Syncthing per laptop, started at boot.** Two copies (one per account) would fight over ports 8384 and 22000 and the same folder. SyncTrayzor starts Syncthing only when its own account signs in, so [`tools/syncthing-boot-task.ps1`](../../tools/syncthing-boot-task.ps1) (run elevated) replaces it with the task `\Syncthing (save sync)`:
  - It runs at startup as alice, "whether user is logged on or not", without a stored password (S4U). It has no time limit, runs on battery and restarts on failure.
  - **From the other account, `-User alice` asks for alice's password** (since 2026-12-07, follow-up 106). Windows lets an admin register an S4U task for another account only with that account's password. Without it, `-User alice` from `guest` was refused on 2026-12-06 ([incident](../incidents/2026-12-06-s4u-task-register-denied-for-other-account.md)). The script checks the password before changing anything and registers the task through the COM API as S4U. The password isn't stored ([research](../research/s4u-task-for-another-account.md)). On 2026-12-07 the Omen's task was re-registered this way from `guest`, elevated, with nobody signing in or out (`C:\Users\Public\Documents\fu106-4.txt`): S4U, boot trigger, owned by Administrators with only `FR` for `alice`, Syncthing back at Medium integrity, homelab connected, `ludusavi` idle with no errors. The previous task's XML is `C:\Users\Public\Documents\syncthing-task.bak-20261207.xml`. Run from alice's own session, the script needs no password.
  - **An S4U task gets alice's full admin token** (High integrity, Administrators enabled), though it says RunLevel Limited ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). So since 2026-12-06 the script doesn't point the task at `syncthing.exe`. It points it at [`tools/syncthing-launch.ps1`](../../tools/syncthing-launch.ps1), installed as `C:\ProgramData\SyncthingBoot\syncthing-launch.ps1`:
    - The launcher starts `syncthing.exe` with the AcctBridge runner's reduced token: Safer "normal user", Medium integrity, Administrators deny-only. If that token can't be made, Syncthing doesn't start.
    - Syncthing runs in a kill-on-close job object, so stopping the task stops Syncthing too (Unverified: not tried yet).
    - The launcher runs with the admin token, so its folder gives only Administrators and SYSTEM write access (Users read and execute), with Administrators as owner. The setup script refuses a folder owned by anyone else. The launcher resets `PSModulePath` to the machine's before any cmdlet loads, because a module planted in the user's `Documents\WindowsPowerShell\Modules` would otherwise run with the admin token (a fake `Microsoft.PowerShell.Utility` did, in a test on 2026-12-06). It also points `TEMP` into its own folder, because `Add-Type` compiles there.
    - It logs each start and exit to `C:\ProgramData\SyncthingBoot\launch.log`.
    - **The Omen runs this form** (verified 2026-12-06). **The Surface still runs `syncthing.exe` directly**, so probably with the admin token: its GUI on `127.0.0.1:8384` has no password, so any process of any signed-in account could add a folder anywhere on the disk with admin rights. Follow-up 105 checks it and re-runs the script there.
  - It runs SyncTrayzor's `syncthing.exe` with alice's home (`serve --no-browser --home=… --log-file=…\syncthing.log`), so the device ID and config don't change and homelab needed no change.
  - SyncTrayzor's autostart (the HKCU `Run` value) and its Public Desktop shortcut are retired. Starting SyncTrayzor by hand anyway does no harm, because its Syncthing finds the home folder locked and exits.
  - The Public Desktop has `Save sync status.url`, which opens `http://127.0.0.1:8384/`. The local GUI has no password, so any signed-in account can open it.
- **Ludusavi in the second account:** [`tools/ludusavi-second-account.ps1`](../../tools/ludusavi-second-account.ps1), copied to `C:\Tools\ludusavi\`.
  - `-Stage` as alice puts alice's `config.yaml` and the chosen Desktop shortcuts in `C:\Users\Public\ludusavi-handoff\`, because the second account can't read alice's profile.
  - `-Apply` in the second account writes its `config.yaml` with the bidirectional redirect `C:/Users/<second>` ↔ `C:/Users/alice`, adds the PATH entry and copies the shortcuts.
  - `-Restore <game>` restores a game into the second account, and checks with a backup preview that every file is `Same`. It refuses if that account already has different save files.
  - Its transcript goes to the handoff folder.
- **The redirect, tested 2026-11-26** in a scratch config (`ludusavi --config <dir>`) before it was used: a backup writes the redirected paths, and a restore maps alice's paths into the second profile. RimWorld's first backup as `ShreyasJenner` stores its files under `drive-C\Users\alice\AppData\LocalLow\…`.
- **Moving a game to the other account:** retire its shortcut in the old account, move that account's live saves out of the save location (or the old account backs up stale saves under the same paths), and add the game to the old account's `backup.ignoredGames`. Don't `-Stage` a config with that ignore in it for an account that should play the game.
- A shortcut made by `addgame` lands only on the Desktop of the account that runs it.

**The Omen's Windows** (set up 2026-11-22, follow-up 52, everything run as `alice`, bob's account):
- **SyncTrayzor** 2.2.0 (x64) is in `C:\Program Files\SyncTrayzor\`. It bundles Syncthing v2.1.7, at `%APPDATA%\SyncTrayzor\syncthing.exe`. homelab saw it running v2.2.0 on 2026-12-12, so it has probably upgraded itself (not checked on the laptop). The installer isn't code-signed, but its SHA-512 matched the release's `sha512sum.txt.asc`. Syncthing's home is `C:\Users\alice\AppData\Local\Syncthing\`, and its `config.xml` holds an API key, so filter it with `Select-String` for the tag you need.
- **Syncthing options:** `globalAnnounceEnabled`, `localAnnounceEnabled`, `relaysEnabled` and `natEnabled` are all `false`, and homelab's address is `tcp://192.0.2.10:22000` (verified 2026-11-22).
- **Ludusavi** v0.31.0 is portable, at `C:\Tools\ludusavi\ludusavi.exe`. Its config is `%APPDATA%\ludusavi\config.yaml`:
  - `backup.path` and `restore.path` are `C:\GameSaves\ludusavi`.
  - A root with `store: other`, `C:\Games`, sits next to the auto-detected Steam, Epic, Ubisoft and Microsoft roots.
  - The secondary manifest is `C:\GameSaves\ludusavi\vn-manifest.yaml`.
  - Retention is 2 full and 5 differential backups, in the simple format. The retention setting didn't save from the GUI, so it was set in `config.yaml`.
  - Cloud sync is off (`remote: ~`).
- **Games set up:** Hentai Prison, a portable game (no uninstall entry) with its saves in its install folder, `<base>/savedata` (32 files, about 2 MB). It has no entry in Ludusavi's manifest, so it has one in `vn-manifest.yaml`. It was flattened from `…\hp_fullmaster_20250630\` to `C:\Games\Hentai Prison\HENPRI.exe`, so the save path stays `<base>/savedata` whatever build folder a later version comes in. Its shortcut is `Desktop\Hentai Prison.lnk`, with Start in `C:\Games\Hentai Prison`.
- **LeyLine** (set up 2026-11-23 with `addgame`) is at `C:\Games\A Clockwork Ley-Line The Borderline of Dusk`. It needs no `vn-manifest.yaml` entry: Ludusavi's manifest has it as `A Clockwork Ley-Line: The Borderline of Dusk`, with 23 save files (3.4 MB) in `Documents\UNiSONSHiFT\A Clockwork Ley-Line - The Borderline of Dusk\save`. Its first backup is `backup-20261123T081039Z`.
  - It was moved from `C:\Games\LeyLine-old\LeyLine\` to that folder, flattened like Hentai Prison. The new folder name is the manifest's `installDir`. With the old name, the setup script's fuzzy match offered only "Valley".
  - Its shortcut is `Desktop\A Clockwork Ley-Line The Borderline of Dusk.lnk` → `wrap --name "A Clockwork Ley-Line: The Borderline of Dusk" … -- "…\LeyLine.exe"`, Start in the game folder.
  - The old unwrapped `LeyLine - Shortcut.lnk` was retired, then deleted with its folder on 2026-11-23. The old copy in `Desktop\Logs` (game files only, 1.88 GB, no saves) was deleted on 2026-11-23. The game folder in `C:\Games` is now the only copy.
  - Set up on the Surface too, on 2026-11-23 (see the Surface's list below).
- **9-nine- Episode 1** (set up 2026-11-29 by hand, the script's steps in order) is at `C:\Games\9-nine- Episode 1`, with `nine_kokoiro.exe` at the top (2.55 GB). Ludusavi's title is `9-nine-:Episode 1`.
  - **Why by hand:** the manifest knows the title but lists no save files, only Steam Cloud and `installDir` `nine_kokoiro`. The script would match the title, find no saves and make no backup, and the first wrapped quit would back up nothing (fixing the script is follow-up 90). So the `vn-manifest.yaml` entry came first: the same title, `installDir` `9-nine- Episode 1`, and `<base>/savedata` (a KiriKiri game). A secondary entry with the same title merges with the primary one. The backup preview then found all 10 files (203 KiB). The manifest from before is `~\vn-manifest.yaml.bak-20261129`.
  - **The move:** its Inno Setup installer (Sekai Project, per-user, installed 2026-09-28) had put it in `%LOCALAPPDATA%\Programs\9-nine- Episode 1`, so the whole folder was moved to `C:\Games` (same drive, so only renamed). The SHA-256 of the saves from before is in `~\9-nine-ep1-savedata-hashes-20261129.txt`.
  - **Uninstall entry:** in `HKCU\…\Uninstall\{C774B1A6-455A-4317-8FB7-7B226BCCED31}_is1`, `Inno Setup: App Path`, `InstallLocation`, `DisplayIcon`, `UninstallString` and `QuietUninstallString` now point at the new folder. The key from before is `~\9-nine-ep1-uninstall.bak-20261129.reg`. `unins000.dat` still records the old file paths, so the uninstaller wouldn't remove the game files: to remove the game, delete the folder and the key.
  - **Shortcut:** the installer's `Desktop\nine_kokoiro - Shortcut.lnk` is in `~\ludusavi-retired-shortcuts-20261129\`. It had no Start menu shortcut. The wrapped one is `Desktop\9-nine-Episode 1.lnk` → `wrap --name "9-nine-:Episode 1" … -- "…\nine_kokoiro.exe"`, Start in the game folder.
  - **First backup:** `backup-20261130T003404Z` (10 files), made with `ludusavi backup --force` before the first wrapped launch. It reached homelab (SyncTrayzor showed Up to Date), and a wrapped launch, save and quit made a `-diff` backup (user, 2026-11-29). Not on the Surface.
  - Undo, in order: delete `Desktop\9-nine-Episode 1.lnk` and `C:\GameSaves\ludusavi\9-nine-_Episode 1`, move the retired shortcut back to the Desktop, `reg import "$HOME\9-nine-ep1-uninstall.bak-20261129.reg"`, `Move-Item 'C:\Games\9-nine- Episode 1' "$env:LOCALAPPDATA\Programs\9-nine- Episode 1"`, then copy `~\vn-manifest.yaml.bak-20261129` back over `C:\GameSaves\ludusavi\vn-manifest.yaml`.
- **Tested 2026-11-22:** a wrapped launch restored, ran the game and backed up when it quit (`backup-…-diff`). The new `save0014` reached `saves/ludusavi/Hentai Prison/` on homelab within seconds, with no conflict files.
- **Known behaviour:**
  - **A console window opens with each wrapped launch** (user, 2026-11-22).
  - **`--gui` shows no dialog when there's nothing to ask.**
- **What was done for a new game:** a `ludusavi backup --force "<title>"` before its first wrapped launch, so the first restore finds a backup equal to the live save. A game with no backup yet is fine too: on the Surface on 2026-11-22, `wrap --name RimWorld --force --ask-downgrade -- cmd /c exit 0` printed "This game does not have a backup to restore", ran the command, wrote nothing and exited 0 (without `--gui`; whether `--gui` shows that line as a dialog is untested).
- **Setting up games with the script:** to add one game, drag its folder onto [`tools/addgame.cmd`](../../tools/addgame.cmd), or run `addgame <folder or name>`. That runs [`tools/ludusavi-setup-games.ps1`](../../tools/ludusavi-setup-games.ps1) with `-Apply` for that game. Both files have to sit in the same folder. Run without `-Apply` and without a game, the `.ps1` does a dry run over every folder in `C:\Games`. For each game it:
  - offers to move a folder from outside `C:\Games` into it (asks first; only on the same drive);
  - works out the Ludusavi title. For a game Ludusavi doesn't know, it asks where the saves are, and adds a `vn-manifest.yaml` entry for the paths you give it:
    - It offers the save-like folders it finds in the install (`savedata`, `saves`, …). You can also drag or type any other path, and several are fine.
    - It turns each path into a manifest placeholder, so the entry works on both laptops: `<base>/…` for the game folder, then `<winAppData>`, `<winLocalAppData>`, `<home>/AppData/LocalLow`, `<winDocuments>`, `<winPublic>`, `<winProgramData>`, `<winDir>` and `<home>`. Brackets are escaped as `[[]` and `[]]`, because manifest paths are globs.
    - It refuses the whole game folder, and asks before adding a folder over 500 MB or one that doesn't exist yet.
    - It shows the entry and asks before adding it. It copies the file to `~\vn-manifest.yaml.bak-<timestamp>` first;
  - previews the saves, lists the backups and picks the exe;
  - with `-Apply`, moves unwrapped shortcuts to the game to `~\ludusavi-retired-shortcuts-<date>\` (a Public Desktop one brings up a UAC prompt), makes the first backup (only when saves exist and no backup does) and creates the wrapped Desktop shortcut.

  It writes a transcript to `~\ludusavi-setup-<timestamp>.txt` and prints undo lines. It starts Ludusavi with `__COMPAT_LAYER=RunAsInvoker`, so a "Run as administrator" flag on `ludusavi.exe` doesn't block it. Dry runs were checked on the Surface on 2026-11-22. The save-path step was checked on 2026-11-23 with a made-up game, a scratch `vn-manifest.yaml` and a scratch Ludusavi config (`ludusavi --config <dir>`). Ludusavi found both test saves from the generated entry: one in `<base>/savedata`, and one in `<winAppData>/ZzqFake [[]Studio[]]/Saves`. The move into `C:\Games` and the UAC move were not tested.
- **Removing a game with the script** (written 2026-11-29; installed on the Surface 2026-11-30, first real run that day on Hentai Prison, two bugs fixed since, [incident](../incidents/2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md)): drag its folder onto [`tools/removegame.cmd`](../../tools/removegame.cmd), or open it and drag the folder or the game's Desktop shortcut into the window, or run `removegame <folder, shortcut or name>`. That runs [`tools/ludusavi-remove-game.ps1`](../../tools/ludusavi-remove-game.ps1) with `-Apply`, one game per run. Both files sit next to `sunshine-sync-apps.ps1` in `C:\Tools\ludusavi\`. Without `-Apply`, the `.ps1` is a dry run. It:
  - only removes a folder directly in `C:\Games`, and refuses a junction or symlink. It stops if the game is running;
  - takes the Ludusavi title from the wrapped shortcut, or from `ludusavi find`;
  - keeps the saves:
    - If the live saves differ from the newest backup and a live file is newer, it makes a backup, then checks that Ludusavi now reports `Same`.
    - If none is newer, the newest backup is probably the other laptop's. It stops, because a backup then would make the older saves the newest.
    - It also stops if a save-like folder in the game folder (`savedata`, `saves`, …) holds files Ludusavi doesn't back up;
  - asks Syncthing over its REST API to rescan and waits up to a minute for homelab to have everything (best effort: the backup stays on the laptop either way). Syncthing's `config.xml`, which holds the API key, is in alice's profile. So in a second account (`ShreyasJenner`, `guest`) this step only works from an elevated PowerShell. Without admin, it says it can't read the config and goes on ([incident](../incidents/2026-12-04-removegame-syncthing-config-access-denied.md));
  - after you type `delete`:
    - moves every shortcut to the game to `~\removegame-retired-shortcuts-<date>\`;
    - removes its Sunshine app with `sunshine-sync-apps.ps1 -Remove "<title>"`;
    - exports its Apps & features entry to `~\removegame-uninstall-<timestamp>-<n>.reg` and deletes it, without running the uninstaller;
    - deletes the folder with `rmdir /s /q`. That can't be undone, so keep the installer or archive.

  It never touches `C:\GameSaves\ludusavi` or `vn-manifest.yaml`, so reinstalling to the same `C:\Games\<name>` and running `addgame` brings the saves back. It writes `~\removegame-<timestamp>.txt` and prints undo lines for everything but the folder.
  - **On the Surface** (2026-11-30, verified):
    - `removegame.cmd`, `ludusavi-remove-game.ps1` and the new `sunshine-sync-apps.ps1` were copied to `C:\Tools\ludusavi\`. Their SHA-256 hashes match the repo's. The previous `sunshine-sync-apps.ps1` is `sunshine-sync-apps.ps1.bak-20261129`.
    - `Desktop\Remove game.lnk` points at `C:\Tools\ludusavi\removegame.cmd`, Start in `C:\Tools\ludusavi`, with the `shell32.dll,31` icon. Drag game folders onto it, as with Add game.
    - Undo: delete the shortcut and the two new files, then copy the `.bak-20261129` back over `sunshine-sync-apps.ps1`.
    - **Dry run on Hentai Prison**, given by folder name, made no change (`~\removegame-20261130-000008.txt`):
      - The title came from the wrapped shortcut.
      - 52 save files were `Same` as the newest of 7 backups (`backup-20261130T074210Z`), so no backup was needed.
      - No uncovered files were reported, so the script reads Ludusavi's API paths correctly.
      - It planned to retire `Desktop\Hentai Prison.lnk`, remove the Sunshine app and delete the 6.66 GB folder, with no Apps & features entry.
    - **First real run** (2026-11-30, `~\removegame-20261130-000237.txt`): Hentai Prison was given as its Desktop shortcut, dragged into the window. That input works.
      - Verified afterwards: the saves were checked and the shortcut retired; the folder is gone; all 7 backups and the manifest entry are intact; a restore preview finds 52 files.
      - Two steps went wrong: the Sunshine app wasn't removed, and Syncthing was reported as disconnected when it wasn't. Both are fixed, and the fixed scripts are in `C:\Tools\ludusavi\` with matching hashes. The previous copies are `*.bak-20261130`, and the app was then removed with `-Remove`. The Syncthing fix was verified on 2026-12-04, below ([incident](../incidents/2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md)).
    - **Tests on 2026-12-04** (follow-up 92, as `ShreyasJenner`, outputs `~\fu92-*.txt`; verified):
      - **Folder path:** a dry run on `C:\Games\RimWorld` gave the title `RimWorld` from Ludusavi's find (its shortcut is the wait-script form, follow-up 95). It found 17 saves `Same` as the newest of 10 backups and no uncovered files. The plan was the HKLM entry `RimWorld_is1` and the 0.95 GB folder, with no shortcut and no Sunshine app.
      - **Real run on RimWorld**, from an elevated PowerShell so the Syncthing step could read alice's config. It printed `Syncthing: homelab (homelab) has all of ludusavi (100%)`, so the 2026-11-30 fix works. It exported the entry to `~\removegame-uninstall-20261204-215633-1.reg`, then deleted it and the folder. The export was deleted later that day, because the 1.6 install doesn't use the old entry. `Desktop\RimWorld.lnk` and the saves (`Same`, 17 files) were untouched. The mods were copied out beforehand, because `C:\Games\RimWorld\Mods` isn't synced. Then RimWorld 1.6 was installed to the same folder and the mods were copied back (details under RimWorld below). A launch from the existing shortcut loaded the colony, and the quit made `backup-20261205T061140Z-diff`, with the live saves `Same` afterwards. Run `addgame` after a reinstall only for a plain-wrap game: for RimWorld it would replace the wait-script shortcut (follow-up 95).
      - **Drag onto the `.cmd`:** dropping `Desktop\Fields of Mistria.lnk` onto `C:\Tools\ludusavi\removegame.cmd` passed the `.lnk` itself (`-Apply C:\Users\ShreyasJenner\Desktop\Fields of Mistria.lnk`), and the title came from the wrapped shortcut. At the prompt, `no` stopped it with nothing removed.
      - That non-elevated run printed two `Test-Path : Access is denied` errors and "no config.xml found" for Syncthing. The fixed `ludusavi-remove-game.ps1` now says it can't read the config. It's installed with the repo's SHA-256 (`3536a739…`, ignoring line endings), and the rerun printed the new line. The previous copy is `ludusavi-remove-game.ps1.bak-20261204` ([incident](../incidents/2026-12-04-removegame-syncthing-config-access-denied.md)).
      - **Hashes:** the repo's `tools/*.ps1` are checked out with CRLF line endings, and the installed `sunshine-sync-apps.ps1` has LF. So compare the hashes with the CRs stripped.
  - **On the Omen** (2026-12-12, as alice, verified):
    - `removegame.cmd`, `ludusavi-remove-game.ps1` and `sunshine-sync-apps.ps1` were copied to `C:\Tools\ludusavi\`. None was there before, so nothing was backed up. Their SHA-256 hashes, CRs stripped, match the repo's.
    - alice's `Desktop\Remove game.lnk` is made as on the Surface: `C:\Tools\ludusavi\removegame.cmd`, Start in `C:\Tools\ludusavi`, the `shell32.dll,31` icon.
    - Undo: delete the shortcut and the three files.
    - Not done yet (follow-up 92): `guest`'s shortcut, a dry run, and the Syncthing wait.
- **`addgame` on the Omen** (2026-11-22): `addgame.cmd` and `ludusavi-setup-games.ps1` were copied from the repo's `tools/` to `C:\Tools\ludusavi\`. Their SHA-256 hashes match the repo's. Recopy both after changing them. Recopied on 2026-11-23 after the save-path change (`ca3732a`), and the hashes match again. The previous script is in `C:\Tools\ludusavi\ludusavi-setup-games.ps1.bak-20261123`. `Desktop\Add game.lnk` points at `addgame.cmd`, for dragging folders onto. `C:\Tools\ludusavi` was added to the user PATH. The old PATH is in `~\user-path.bak-20261122.txt`. Undo: `[Environment]::SetEnvironmentVariable('Path', (Get-Content "$HOME\user-path.bak-20261122.txt"), 'User')`, then delete the two files and the shortcut.
- **Retire the old copy when a game moves into `C:\Games`.** A copy left elsewhere, with its own shortcut, is played without Ludusavi ([2026-11-22](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)).
- **Syncthing runs from the boot task** `\Syncthing (save sync)` since 2026-12-06 (follow-up 66), through the launcher, with a reduced token ([Two accounts on a laptop](#two-accounts-on-a-laptop)). Before that, SyncTrayzor started it only when alice signed in, so nothing synced while only `guest` was signed in.
  - **Set up** with `syncthing-boot-task.ps1 -Apply`, elevated, signed in as alice (`C:\Users\Public\Documents\fu66\fu66-1c-apply.txt`). Afterwards, both `syncthing.exe` processes ran in session 0, owned by alice, at **Medium** integrity. homelab was connected at `192.0.2.10:22000`, and `ludusavi` was idle with 0 needed. The launcher's SHA-256 with CRs stripped is `48EB0A3602C8272B09D7F94E99F36BF321C27DF21210C3C928BF238A8C49E80E`, the repo's.
  - **After a reboot (verified 2026-12-06):** with only `guest` signed in, `launch.log` shows `started pid 18300 (reduced token)` 36 s after boot, and homelab was connected 3 s later.
  - **Checking it from `guest`:** `guest` can't read the task's details unelevated (`Get-ScheduledTaskInfo`: "Access is denied"). The REST API key is in alice's `config.xml`, so query Syncthing as alice, through AcctBridge (`tools/acctbridge-run.ps1 -Target alice`), or use the Save sync status page. `launch.log` is readable by every account.
  - **Backups:** the `Run` key is in `C:\Users\alice\synctrayzor-run.bak-20261206.reg`, and `SyncTrayzor.lnk` is in `C:\Users\alice\synctrayzor-retired-20261206\`. The Public Desktop has `Save sync status.url`.
  - **Undo** (elevated, as alice): `Stop-ScheduledTask 'Syncthing (save sync)'; Unregister-ScheduledTask 'Syncthing (save sync)' -Confirm:$false`, `reg import "C:\Users\alice\synctrayzor-run.bak-20261206.reg"`, move `SyncTrayzor.lnk` back to `C:\Users\Public\Desktop`, delete `Save sync status.url` and `C:\ProgramData\SyncthingBoot`, then start SyncTrayzor.
- **`guest`** (local, Administrator) has Ludusavi from `ludusavi-second-account.ps1` since 2026-12-06 (follow-up 66):
  - Its `config.yaml` is alice's plus the redirect `C:/Users/guest` ↔ `C:/Users/alice`. Its PATH has `C:\Tools\ludusavi`, and its Desktop has `Add game.lnk` and `RimWorld.lnk`.
  - The script found that it can modify `C:\GameSaves\ludusavi` and `C:\Games`, and that its Documents folder is `~\Documents`, as alice's is.
  - `ludusavi-second-account.ps1` and `ludusavi-wait-game.ps1` were copied to `C:\Tools\ludusavi\` with the repo's hashes. `-Stage` was run as alice through AcctBridge, with `Add game.lnk` only, and `-Apply` as `guest`. Transcripts: `C:\Users\Public\ludusavi-handoff\second-account-guest-20261206-*.txt`. The staged config and shortcut were deleted afterwards.
  - Undo, as `guest`: delete `%APPDATA%\ludusavi\config.yaml` and the two shortcuts, and put the PATH back from `~\user-path.bak-20261206.txt`.
  - **Since 2026-12-10, `guest` can't read alice's profile unelevated** (follow-up 55 removed a grant that had let it), as on the Surface. Nor can alice read guest's (follow-up 111, verified 2026-12-10). Through AcctBridge as `guest`, unelevated, the reads of `C:\Users\alice`, its Desktop and Syncthing's `config.xml` were denied. Ludusavi's backup and restore previews of RimWorld still processed the game with no errors (`C:\Users\alice\fu55-8-check.txt`, deleted on 2026-12-10 once recorded). So `removegame` in `guest` needs an elevated PowerShell for its Syncthing step here too. Verified 2026-12-10.
- **RimWorld, in `guest`** (2026-12-06, follow-up 66; verified):
  - **Install:** 1.6.4850 rev645, the Surface's version, from a ready-installed folder in a zip. Its inner game folder went to `C:\Games\RimWorld`, with `RimWorldWin64.exe` at the top. No AppCompat flag is set on it, and it has no uninstall entry. The zip is in `guest`'s `Downloads`.
  - **Mods:** `C:\Games\RimWorld\Mods` has the Surface's four (CommonSense 302 files, Map_Preview 147, settlementinventory 26, HarmonyMod 17, plus `Place mods here.txt`: 493, the Surface's count). It also has two the Surface doesn't, **CapesAndArmor** (83) and **No.Job.Authors** (13). They're inactive, because the synced `ModsConfig.xml` doesn't list them. Activating one here would sync a mod list the Surface can't load, so install it there first. Only the file counts were compared, because the Surface's hash list had been deleted.
  - **Old saves deleted:** `guest` already had RimWorld files from April–May 2026 (an install from before the Playbook): 25 files, including the colonies Servants of Kthulu, Herterlium and The Sanguine Empire, and its own config. A restore would have overwritten six config files, and the next backup would have sent the old colonies to the Surface. The user chose to delete them. The list of names, sizes and dates is in `C:\Users\guest\fu66-4-old-rimworld-deleted.txt`.
  - **Shortcut:** `Desktop\RimWorld.lnk` is the Surface's wait-script form, made directly rather than through `addgame`. With no live saves and backups already there, `addgame` would only have made a plain-wrap shortcut, to be replaced anyway. Before the first launch, a restore preview listed 17 files as `New` under `C:/Users/guest/AppData/LocalLow/…`.
  - **Test (after the reboot, only `guest` signed in):** the wrapped launch restored the Surface's saves. `Tedquaentdos` was played from 17:43 to 17:48 and saved, and the wait-script backed up 17 s after the quit (`~\ludusavi-wait-game.log`, `backup "RimWorld" exit 0`), making `backup-20261207T014834Z-diff`. Syncthing then reported homelab at 100% with 0 items needed. An earlier `ls` on homelab ran before the sync and missed it, as in [the Surface's incident](../incidents/2026-11-26-surface-backup-checked-before-sync.md). The conflict count was 0.
- **The Omen's `addgame.cmd` is older than the repo's** (found 2026-12-06): it has no Sunshine step. The Omen has no Sunshine, so nothing is missing, but recopy it before relying on that.

**The Surface's Windows** (`LAPTOP-3`, an Intel Surface Laptop 5, so x64 builds; set up 2026-11-22, follow-up 53, everything run as `alice`):
- **SyncTrayzor** 2.2.0 (x64) is in `C:\Program Files\SyncTrayzor\`, the same release as the Omen's. It bundles Syncthing v2.1.7, and was running v2.2.0 on 2026-12-12, as on the Omen. The installer's SHA-512 matched `sha512sum.txt.asc`. The downloaded installer was deleted afterwards. Syncthing's home is `C:\Users\alice\AppData\Local\Syncthing\`, with the GUI on `127.0.0.1:8384`. The backup of its first config is `config.xml.bak-20261122`.
- **Syncthing runs from the boot task** `\Syncthing (save sync)` since 2026-11-26 (follow-up 72), not from SyncTrayzor ([Two accounts on a laptop](#two-accounts-on-a-laptop)). Afterwards it ran in session 0 with the same device ID. homelab was connected at `192.0.2.10:22000`, and the `ludusavi` folder was idle with homelab at 100%.
  - **After a reboot (verified 2026-11-26, follow-up 73):** with only `ShreyasJenner` signed in (`quser`), the task ran 13 s after boot (`LastTaskResult` `267009`, running). Both `syncthing.exe` processes were in session 0, owned by `alice`, and SyncTrayzor wasn't running. homelab's log shows the connection 25 s after boot. A RimWorld backup made as `ShreyasJenner`, `backup-20261127T031818Z-diff`, reached homelab: index 162/162, `needFiles` 0, 0 conflict copies. Wait for Save sync status to show Up to Date before checking the server, because an earlier check missed it by seconds ([incident](../incidents/2026-11-26-surface-backup-checked-before-sync.md)).
  - **Noise after startup:** for about 6 minutes, `syncthing.log` has a `WRN Failed to exchange Hello messages … forcibly closed by the remote host` every 20 s, between `Established secure connection` lines. Those are extra connections that homelab turns away while the first one is up, and they stop by themselves.
  - Backups: the `Run` key in `~\synctrayzor-run.bak-20261126.reg`, and the shortcut in `~\synctrayzor-retired-20261126\`. Undo, elevated: `Unregister-ScheduledTask 'Syncthing (save sync)' -Confirm:$false` (stop it first), `reg import "$HOME\synctrayzor-run.bak-20261126.reg"`, move `SyncTrayzor.lnk` back to `C:\Users\Public\Desktop`, delete `Save sync status.url`, then start SyncTrayzor.
- **`ShreyasJenner`** (local, Administrator, created 2026-11-26) has Ludusavi from `ludusavi-second-account.ps1`. Its `config.yaml` is alice's plus the redirect `C:/Users/ShreyasJenner` ↔ `C:/Users/alice`. Its PATH has `C:\Tools\ludusavi`, and its Desktop has `RimWorld.lnk`, `Add game.lnk` and `Remove game.lnk`. The check found it can modify `C:\GameSaves\ludusavi` and `C:\Games`, and its Documents folder is `~\Documents`, as alice's is. The transcripts are in `C:\Users\Public\ludusavi-handoff\`. `Remove game.lnk` was added on 2026-12-07 from `alice` through AcctBridge. It's made like alice's: `removegame.cmd`, Start in `C:\Tools\ludusavi`, the `shell32.dll,31` icon (verified). Since that day, `ludusavi-second-account.ps1 -Stage` copies `Remove game.lnk` by default along with `Add game.lnk`, so the first account needs both. Undo, as `ShreyasJenner`: delete `%APPDATA%\ludusavi\config.yaml` and the three shortcuts, and put the PATH back from `~\user-path.bak-20261126.txt`.
- **Syncthing options**, set through the local REST API (`PATCH /rest/config/options`, with the API key read from `config.xml` and never printed): `globalAnnounceEnabled`, `localAnnounceEnabled`, `relaysEnabled`, `natEnabled` and `announceLANAddresses` are `false`, and `urAccepted` is `-1`. homelab is added at `tcp://192.0.2.10:22000`. There was no default folder to remove (verified 2026-11-22).
- **The `ludusavi` folder** is at `C:\GameSaves\ludusavi`: Send & Receive, shared with homelab only, no versioning. It synced 42 files (2.8 MB) within seconds.
- **Ludusavi** v0.31.0 is portable, at `C:\Tools\ludusavi\ludusavi.exe`. The zip's SHA-256 matched the GitHub release's digest. `%APPDATA%\ludusavi\config.yaml` matches the Omen's:
  - `backup.path` and `restore.path` are `C:/GameSaves/ludusavi`.
  - A `store: other` root `C:/Games` sits next to the auto-detected Steam and Microsoft roots. There's no Epic or Ubisoft here.
  - `manifest.secondary` is `C:/GameSaves/ludusavi/vn-manifest.yaml`.
  - Retention is 2 full and 5 differential.
  - The defaults it replaced are in `config.yaml.bak-20261122`. The file was edited by hand, and `ludusavi config show` read it back.
- **Games set up:** Hentai Prison, from the user's `HENTAI PRISON Update.zip`, extracted in `Downloads`. Its inner build folder `hp_fullmaster_20250701` was **moved** to `C:\Games\Hentai Prison`, so `HENPRI.exe` is at the top and no second copy exists (22 files, 6.65 GB). The zip was deleted afterwards (user, 2026-11-22). No copy of build `0701` is kept anywhere else, and `media/games/setups` has none. The game had never been started there. Its shortcut is `Desktop\Hentai Prison.lnk`: target `C:\Tools\ludusavi\ludusavi.exe`, the same `wrap` arguments as the Omen's, and Start in `C:\Games\Hentai Prison`. Its first launch was the wrapped one, which restored the Omen's 30 save files into `savedata`.
  - **Removed from the Surface on 2026-11-30 with `removegame`** (user). Its 52 save files were `Same` as `backup-20261130T074210Z`. The shortcut is in `~\removegame-retired-shortcuts-20261130\`, and the folder is deleted. No copy of build `0701` is left anywhere, so a reinstall needs a new download. The 7 backups and the `vn-manifest.yaml` entry stay, and the Omen's copy is untouched. Its Sunshine app was left behind by a bug and removed afterwards ([incident](../incidents/2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md)).
- **RimWorld** (set up 2026-11-22 with `ludusavi-setup-games.ps1 -Game RimWorld -Apply`, from an admin PowerShell). The GOG installer put it in `C:\Games\RimWorld`. Ludusavi's manifest knows it by its exact title: saves and config are in `<home>/AppData/LocalLow/Ludeon Studios/RimWorld by Ludeon Studios` (`Saves`, `Config`). It had never been run here, so the first wrapped launch had nothing to restore. Its first backup, `backup-20261123T073608Z`, was made when it quit (user, 2026-11-22). Its shortcut is `Desktop\RimWorld.lnk` → `wrap --name "RimWorld" … -- "C:\Games\RimWorld\RimWorldWin64.exe"`, Start in `C:\Games\RimWorld`. The installer's unwrapped `Public\Desktop\RimWorld.lnk` is in `~\ludusavi-retired-shortcuts-20261122\`. A "Run as administrator" flag on `RimWorldWin64.exe` was removed the same day ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)). Mods live in `C:\Games\RimWorld\Mods`, which isn't synced. Only the mod list in `Config\ModsConfig.xml` is, so both laptops need the same mods (none on 2026-11-26). On the Omen since 2026-12-06, in `guest` (the Omen's list above).
  - **Reinstalled as 1.6 on 2026-12-04** (follow-up 92's `removegame` test; verified):
    - **Before:** the folder held 1.5.4063 rev1071 and four mods: HarmonyMod, Map_Preview_v1.13.3, RimWorld_CommonSense-master and settlementinventory-master (493 files). They were copied to `~\rimworld-mods-bak-20261204\` (as `ShreyasJenner`), with the hash list `rimworld-mods-bak-20261204.sha256.txt` beside it. Both were deleted after the reinstall, once a check against that list found all 493 files unchanged in the live `Mods` folder (`~\fu92-5-cleanup.txt`). So the only copy of the mods is now the live one.
    - **Removed and reinstalled:** `removegame` removed the folder and the uninstall entry `RimWorld_is1`. The user installed the update to `C:\Games\RimWorld`, and `Version.txt` now reads 1.6.4850 rev645. No RimWorld Apps & features entry exists since then, and no AppCompat flag is set on the exe. The installer added no shortcut.
    - **Mods back:** the mods were copied back, and all 493 backed-up files match. The colony `Tedquaentdos (Permadeath)` loaded with Harmony, settlementinventory and CommonSense active. `Player.log` noted the save is from 1.5.4063 and the game is now 1.6.4850. Map_Preview is installed but not in the active list.
    - **The Omen has the same** since 2026-12-06 (follow-up 66): 1.6.4850 and these four mods, plus two inactive extras (the Omen's list above).
  - **Moved to `ShreyasJenner` on 2026-11-26** (follow-up 72). alice's live saves first matched the newest backup (`Same`) and a hashed copy, `~\rimworld-alice-bak-20261126\`, with the hash list beside it. `-Restore RimWorld` put 8 files into `C:\Users\ShreyasJenner\AppData\LocalLow\…`, all `Same` afterwards. In alice, `Desktop\RimWorld.lnk` went to `~\ludusavi-retired-shortcuts-20261126\`, and the live folder was moved, after another hash check, to `~\rimworld-alice-live-20261126\`. `RimWorld` was added to alice's `backup.ignoredGames` (`config.yaml.bak-20261126`), and alice's backup preview now finds nothing.
  - **Test (2026-11-26):** played from `ShreyasJenner`'s wrapped shortcut, it made `backup-20261127T014945Z-diff`, owned by `laptop-3\ShreyasJenner`. homelab was at 100%, with 0 conflict copies. No unwrapped RimWorld shortcut is left in either Start menu (checked 2026-11-26).
  - **Shortcut since 2026-12-02:** `Desktop\RimWorld.lnk` → `wrap --name "RimWorld" --force --ask-downgrade --no-backup --gui -- "…\powershell.exe" … -File "C:\Tools\ludusavi\ludusavi-wait-game.ps1" "C:\Games\RimWorld\RimWorldWin64.exe" -Title "RimWorld"` ([incident](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md)).
    - **Why:** RimWorld restarts itself after a mod change or its Restart button, and plain wrap backed up at the restart and missed the rest of the session. Separately, in this account Ludusavi v0.31.0's backup-side `--ask-downgrade` check reads file times at the redirected alice path. `ShreyasJenner` can't open that path, so after every session it asked "The existing backup is newer than the current data", falsely.
    - **How it works now:** [`tools/ludusavi-wait-game.ps1`](../../tools/ludusavi-wait-game.ps1) waits until no `RimWorldWin64.exe` has been seen for 15 s, then runs `ludusavi backup --force RimWorld`, with no question. It logs to `~\ludusavi-wait-game.log`. The restore at launch keeps `--ask-downgrade`, and that check reads the live files correctly.
    - **Test (2026-12-02):** a session with a restart had one wrapped session from start to quit, no dialog, and `backup-20261202T222904Z-diff` 18 s after the quit, all 18 files `Same`.
    - **The other tools don't recognize this shortcut as RimWorld's:** `addgame`, `removegame` and `sunshine-sync-apps.ps1` take the first path after `--` as the game, and here that's PowerShell (follow-up 95).
    - Backups of the shortcut: `~\RimWorld.lnk.bak-20261202` (the original) and `-2`. Undo: copy the first back to the Desktop, and delete the script from `C:\Tools\ludusavi\`.
    - **If Ludusavi asks "older… restore?" at launch, answer No** ([runbook](../runbooks/ludusavi-downgrade-prompt.md)).
- **LeyLine** (set up 2026-11-23 with `ludusavi-setup-games.ps1 -Apply`, without admin):
  - **Files:** from the user's download, `Downloads\LeyLine-old.7z` (1.2 GB). Windows' `tar` (bsdtar 3.8.9) extracted it, because 7-Zip isn't installed. It held the same `LeyLine\` folder as the Omen's copy: 51 files, 1.88 GB. That folder was moved to `C:\Games\A Clockwork Ley-Line The Borderline of Dusk`, the same flattened path as the Omen's. The archive was deleted afterwards (user, 2026-11-23). No copy is kept anywhere else, and `media/games/setups` wasn't checked for one.
  - **Ludusavi:** the script found it by its normalized title, `A Clockwork Ley-Line: The Borderline of Dusk`. There were no saves here, and the Omen's 2 backups had already synced, so no backup was made. The first wrapped launch restores the newest one.
  - **Shortcut:** the folder has four exes (`CONFIG.exe`, `LEProc.exe`, `LeyLine.exe`, `leylinelauncher.exe`). `LeyLine.exe` was picked to match the Omen. The shortcut is `Desktop\A Clockwork Ley-Line The Borderline of Dusk.lnk`, Start in the game folder. There was no old shortcut to retire.
  - **First wrapped launch (2026-11-23):** it restored the Omen's 23 save files, then hung at a black screen. Two fixes followed ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)):
    - `LeyLine.exe` has `~ HIGHDPIAWARE` under `HKCU\…\AppCompatFlags\Layers`, because the Surface's 200% scaling at the time (2026-11-23) made its 1280×720 window too big for the screen. The panel has been at 175% since 2026-11-28 ([incident](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md)).
    - The Surface's system locale was set to Japanese (code page 932) for the game's text, because the bundled Locale Emulator doesn't inject on build 26300. The Omen's system locale is Japanese too (Source: user, 2026-11-23; unverified), which is why the game's text is fine there. After the restart, the text read correctly (user, 2026-11-23). That wrapped run's backup, `backup-20261123T084045Z-diff`, reached homelab: 100% complete, no conflict files.
- **9-nine- Episode 1** (set up 2026-11-29 by the user, after the Omen's):
  - **Install:** straight to `C:\Games\9-nine- Episode 1`. The uninstall entry's `InstallLocation` points there, dated 20261129.
  - **No manifest edit here:** the Omen's `vn-manifest.yaml` entry (`<base>/savedata`) reached the Surface through the synced `C:\GameSaves\ludusavi\` folder, and `config.yaml` already reads that file as its secondary manifest.
  - **Shortcut:** `Desktop\9-nine-Episode 1.lnk`, with the same `wrap --name "9-nine-:Episode 1" …` arguments as the Omen's, Start in the game folder.
  - **First wrapped launch:** it restored the Omen's backup, and the game resumed from that save (user). Each exit since has backed up, as at 17:01 and 17:06 on 2026-11-29, during the Sunshine streams (verified 2026-11-29). The 17:01 backup followed a crash, which the wrap handled the same way ([incident](../incidents/2026-11-29-9-nine-crashed-when-a-stream-started.md)).
- **Monkeys** (set up 2026-11-26 by the user with `addgame`; the transcript is `~\ludusavi-setup-20261126-202428.txt`, read 2026-11-29):
  - **Files:** `C:\Games\Monkeys`, a KiriKiri game (`.xp3` archives), 79 files, 3.61 GB, with `monkeys.exe` at the top. There's no uninstall entry, so it was copied or extracted rather than installed.
  - **Ludusavi:** the manifest doesn't know it. The closest title offered was "Monkey Rush", which is a different game. The save folder was given by hand as `<base>/savedata`, so `vn-manifest.yaml` has its own `"Monkeys"` entry (`installDir` `Monkeys`). The manifest from before is `~\vn-manifest.yaml.bak-20261126-202428`.
  - **First backup:** `backup-20261127T042601Z`, 9 files (77.73 KiB), made by the script because saves existed and no backup did.
  - **Shortcut:** `Desktop\Monkeys.lnk` → `wrap --name "Monkeys" --force --ask-downgrade --gui -- "C:\Games\Monkeys\monkeys.exe"`, Start in the game folder. There was no old shortcut to retire, and it has no "Run as administrator" flag.
  - **Sunshine:** an app entry since 2026-11-29 ([Sunshine § One app per VN](sunshine.md#one-app-per-vn)).
  - **Not on the Omen,** as far as the Playbook knows.
- **Tsukihime, `tsukiweb-public`** (set up 2026-11-27 by the user; wrapped 2026-12-12, follow-up 91; verified 2026-12-12). It's a web version of Tsukihime, run locally and played in Firefox, in a Firefox profile of its own:
  - **Files:** `C:\Games\tsukiweb-public`, a Node project (8,466 files, 1.12 GB, with `node_modules`). Its images, music and scenes were built locally into `public\static` and `public\res` by `tools\make-assets.ts`, so it works offline.
  - **Shortcut since 2026-12-12:** `Desktop\Tsukihime.lnk` (minimized, icon `C:\Tools\tsukiweb\icon.ico`, Start in the game folder) → `wrap --name "tsukiweb-public" --force --ask-downgrade --no-backup --gui -- "…\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\tsukiweb\tsukiweb-session.ps1" -Title "tsukiweb-public"`. The shortcut from before is `~\ludusavi-retired-shortcuts-20261212\Tsukihime.lnk`.
  - **A session** ([`tools/tsukiweb-session.ps1`](../../tools/tsukiweb-session.ps1), deployed with the repo's hash):
    - The script starts `npm start -- --port 5173 --strictPort` in a minimized window titled "Tsukihime server". If a server already answers, it uses that one and leaves it running.
    - It opens `http://localhost:5173` with `firefox.exe -profile "C:\Users\alice\tsukiweb-firefox"`. That Firefox is a second instance beside the everyday one, which keeps its own windows.
    - **Close the game's Firefox window to end the session.** The script waits until no `firefox.exe` with that profile folder in its command line has been seen for 15 s. Then it stops the server and runs `ludusavi backup --force "tsukiweb-public"`.
    - It logs to `~\tsukiweb-session.log`. If the game's Firefox is already open, it only opens the game in it, and the run that started it does the backup.
  - **Why a profile of its own:** Firefox is also the everyday browser (user, 2026-12-12). In the everyday profile, the restore before a session would write into storage the open browser holds, and the backup could only run once every Firefox window had closed. 9 of the 24 `firefox.exe` processes had no readable path, so the session is found by its command line, not the exe path as with RimWorld's wait-script.
  - **Saves:** Firefox's localStorage for `http://localhost:5173` (`ls\data.sqlite`), which is why the port is fixed. They're in `C:\Users\alice\tsukiweb-firefox\storage\default\http+++localhost+5173`. Writing there from the Store Firefox works without virtualization (2026-12-12).
  - **Ludusavi:** `vn-manifest.yaml`'s `"tsukiweb-public"` entry is `<home>/tsukiweb-firefox/storage/default/http+++localhost+5173`. It names no laptop-specific folder, so it would also find the saves on the Omen.
    - **History:** `addgame` (2026-11-27, `~\ludusavi-setup-20261127-115839.txt`) had first picked `<base>/src/features/save`, which is source code, and skipped the shortcut with "No game exe found". The entry was then changed by hand to the everyday profile's storage, `…/Packages/Mozilla.Firefox_n80bbvh6b1yt2/LocalCache/Roaming/Mozilla/Firefox/Profiles/49vrzpq8.default-release/storage/default/http+++localhost+5173`. The manifest from before that run is `~\vn-manifest.yaml.bak-20261127-115839`, and the one from before the 2026-12-12 change is `~\vn-manifest.yaml.bak-20261212`.
    - **The move to the new profile (2026-12-12):** the saves were exported with tsukiweb's export (`~\tsukiweb-saves-20261212\2026-12-12_17-00.thfull`) and imported in a first session run without the wrap. That session's backup made the new path the newest one. A restore writes to the path stored in a backup, so a wrapped launch before then would have restored into the everyday profile. The old storage is still in the everyday profile, unused.
    - **Backups:** `backup-20261127T223103Z` (the old path), `backup-20261213T010248Z-diff` (old path, just before the move), `backup-20261213T010547Z-diff` (the first session in the new profile) and `backup-20261213T011027Z-diff` (the first wrapped session, 8.09 KiB). After it, `backup --preview` and `restore --preview` both named only `tsukiweb-firefox` paths, with no change.
  - **Tested 2026-12-12:** the wrapped launch asked nothing. A new save, then closing the window, gave `backup "tsukiweb-public" exit 0` 4 s after the server stopped. Output: `~\fu91-*.txt`.
  - **Without the shortcut:** `C:\Tools\tsukiweb\start-tsukiweb.cmd` still opens the game in the everyday profile, which no longer has the current saves. Don't use it.
  - **Sunshine:** no app entry (user's choice, 2026-12-12). The sync script's dry run lists it as `new`. Stream it through **Desktop**.
  - **The other tools** take the first path after `--` as the game's exe, which here is PowerShell, as with RimWorld (follow-up 95).
  - **Not on the Omen,** as far as the Playbook knows.
- **Fields of Mistria** (a `ShreyasJenner` game, like RimWorld; read 2026-11-29):
  - **Files:** `C:\Games\Fields of Mistria`, created 2026-11-28, 10 files, 0.61 GB, with `FieldsOfMistria.exe` at the top. There's no uninstall entry.
  - **Ludusavi:** its main manifest knows it by its exact title, `Fields of Mistria`. The only backup, `backup-20261129T044514Z` (2026-11-28 20:45), is owned by `laptop-3\ShreyasJenner`.
  - **Shortcut:** none in `alice`'s profile. Whether `ShreyasJenner` has a wrapped one is Unverified, because that profile can't be read from `alice`.
- **Symphonic Rain** (the Steam English release, set up 2026-11-29 23:31 by the user with `addgame`; the transcript is `~\ludusavi-setup-20261129-233146.txt`, read 2026-11-30):
  - **Files:** `C:\Games\Symphonic Rain`, written 2026-11-29 23:30. It has one exe per language (`SR_En.exe`, `SR_Ja.exe`, `SR_Cn.exe`, `SR_Zh.exe`, `SR_Ru.exe`; 32-bit, Direct3D 9, with `steam_api.dll`), plus `ChangeResolution.exe`, the game's resolution tool.
  - **Ludusavi:** its main manifest knows it by its exact title, `Symphonic Rain`. Its saves and `SR.ini` are in `<home>/AppData/Local/KOGADO/SRIntl/`. No backup existed at setup, so none came from the Omen. The first, `backup-20261130T081233Z` (2026-11-30 00:12), holds `SR.ini` and four `.sav` files.
  - **Shortcut:** `Desktop\Symphonic Rain.lnk` → `wrap --name "Symphonic Rain" --force --ask-downgrade --gui -- "C:\Games\Symphonic Rain\SR_En.exe"`, Start in the game folder.
  - **Display:** `SR_En.exe` has `HIGHDPIAWARE` (no `~`) under alice's `HKCU\…\AppCompatFlags\Layers`. Windows' Program Compatibility Assistant wrote it at 2026-11-29 23:48, after full screen had filled only a corner of the panel. Keep it ([incident](../incidents/2026-11-29-symphonic-rain-full-screen-in-a-corner.md)). Full screen switches the panel to 1280×720 and fills it (verified 2026-11-30).
  - **Sunshine:** an app entry (read 2026-11-30). Not tried in a stream yet.
- **`addgame`** is installed (2026-11-22). `addgame.cmd` and `ludusavi-setup-games.ps1` were copied from the repo's `tools/` to `C:\Tools\ludusavi\`, so recopy both after changing them. `Desktop\Add game.lnk` points at `addgame.cmd`, for dragging folders onto. `C:\Tools\ludusavi` was added to the user PATH. The old PATH is in `~\user-path.bak-20261122.txt`. Undo: `[Environment]::SetEnvironmentVariable('Path', (Get-Content "$HOME\user-path.bak-20261122.txt"), 'User')`, then delete the two files and the shortcut.
  - **Since 2026-11-29,** `addgame.cmd` also runs `sunshine-sync-apps.ps1` from the same folder, where Sunshine is installed. It offers each new wrapped shortcut as a Sunshine app ([Sunshine § One app per VN](sunshine.md#one-app-per-vn)). Both were copied from the repo with matching hashes. The `addgame.cmd` from before is `C:\Tools\ludusavi\addgame.cmd.bak-20261129`.
  - **Undo:** copy that file back over `addgame.cmd`, and delete `sunshine-sync-apps.ps1` and `sunshine-ignore.txt`.
- **No "Run as administrator"** on `ludusavi.exe` or on any game. Check with `Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'`, which should list no `RUNASADMIN` for them ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)).
- **The builds differ:** the Surface has `hp_fullmaster_20250701`, the Omen `…20250630`. Saves load both ways (switch test below). Moving the Omen to the same build keeps it that way for later patches, but isn't needed.
- **Switch test, 2026-11-22.** All three steps passed, with no Ludusavi dialog and no conflict files:
  1. On the Omen, a new save was made. It arrived on the Surface as `backup-20261123T065252Z-diff`.
  2. On the Surface, the wrapped launch restored it, and the Omen's save loaded. The new `save0016` reached homelab in `backup-20261123T065423Z-diff`, and `.stversions` kept each replaced `mapping.yaml`.
  3. Back on the Omen, `save0016` loaded.

## Runbooks

- [Restoring an older game save](../runbooks/restoring-an-older-game-save.md)
- [Ludusavi asks whether to restore or back up older data](../runbooks/ludusavi-downgrade-prompt.md)
- [A VN's picture is wrong on the Surface's panel](../runbooks/vn-display-wrong-on-surface.md)

## Incidents

- [2026-11-22: Syncthing usage reporting was on, on every device](../incidents/2026-11-22-syncthing-usage-reporting-on.md)

- [2026-11-22: the first Ludusavi test played the old copy of the game](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)
- [2026-11-22: Ludusavi and RimWorld were set to run as administrator on the Surface](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)
- [2026-11-23: LeyLine hung at a black screen on the Surface, then showed garbled text](../incidents/2026-11-23-leyline-black-screen-on-surface.md)
- [2026-11-26: a Surface backup was checked on homelab before it had synced](../incidents/2026-11-26-surface-backup-checked-before-sync.md)
- [2026-11-27: a force-closed RimWorld session left no Ludusavi backup](../incidents/2026-11-27-rimworld-force-close-left-no-backup.md)
- [2026-11-29: Symphonic Rain's full screen filled only a corner of the Surface's panel](../incidents/2026-11-29-symphonic-rain-full-screen-in-a-corner.md) (resolved)
- [2026-11-30: removegame left Hentai Prison's Sunshine app and misread Syncthing as disconnected](../incidents/2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md) (resolved)
- [2026-12-02: RimWorld's self-restart skipped the backup, and a restore overwrote a colony](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md) (resolved; the colony's play is lost)
- [2026-12-04: removegame couldn't read Syncthing's config from a second account and said it wasn't there](../incidents/2026-12-04-removegame-syncthing-config-access-denied.md) (resolved)
- [2026-12-06: an elevated guest couldn't register the Syncthing boot task for alice](../incidents/2026-12-06-s4u-task-register-denied-for-other-account.md) (resolved; cause found by follow-up 106: S4U for another account needs its password)
