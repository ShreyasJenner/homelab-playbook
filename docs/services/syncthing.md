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
Verified:   2026-11-22
```

## What it's for

Game saves follow the user between the two Windows laptops: the HP Omen, and the Surface (Windows since 2026-11-22, `laptop-3`; paired the same day, follow-up 53). [Ludusavi](https://github.com/mtkennerly/ludusavi) runs on each laptop. It restores a game's saves before each launch and backs them up into `C:\GameSaves\ludusavi` when the game exits. Syncthing keeps that folder the same on both laptops and on homelab. homelab is the always-on peer, because only one laptop is on at a time. It keeps staggered file versions, and its copy sits in `media/games/saves`, which restic backs up every night.

### How a save moves between laptops

Two programs on each laptop share the work:
- **Ludusavi** knows where each game keeps its saves. It copies them into one backup folder, `C:\GameSaves\ludusavi`, and back out again.
- **Syncthing** (inside SyncTrayzor) keeps that one folder the same on every device.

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
- **Before switching laptops, quit the game and wait until SyncTrayzor shows the folder as synced.** Only then shut the laptop down.

A game is synced only once it has been set up: it's in `C:\Games`, Ludusavi finds its saves (from its manifest or an entry in `vn-manifest.yaml`), and it has a wrapped shortcut. The steps are in the [research note](../research/game-save-sync.md#adding-a-new-vn). A forgotten step or two diverged laptops end up as conflict copies, explained in its [switching section](../research/game-save-sync.md#switching-from-laptop-a-to-laptop-b).

## Why this one

Researched on 2026-11-22: [Research: game save sync](../research/game-save-sync.md).
- GOG and JAST sell visual novels as plain installers, with no Steam-style cloud saves.
- Syncthing won over the Nextcloud desktop client on conflict safety. A Syncthing conflict copy reaches every device, and the server keeps versions. A Nextcloud conflict copy stays on the laptop that made it, and it's unclear whether Nextcloud keeps versions on External storage.
- Ludusavi's own rclone sync was ranked third. It asks "upload or download?" at every machine switch without saying which side is newer.
- Playnite's Ludusavi plugin and GOG Galaxy's cloud saves were left out. The plugin restores without `--ask-downgrade`. Galaxy and Ludusavi would race each other to restore the same game.

## How it's set up

- **Image:** `syncthing/syncthing:2`. That tag was the same image as `2.1.7` on 2026-11-22. It follows the 2.x line so the server keeps pace with the laptops' SyncTrayzor. The container is `syncthing`, with `hostname: homelab`, which is the device name the laptops see. The image is built `[noupgrade]`, so updates come from `stacks.sh update`. Its Dockerfile has a `HEALTHCHECK` on `/rest/noauth/health`, and the compose file doesn't repeat it. Sources: [README-Docker](https://github.com/syncthing/syncthing/blob/main/README-Docker.md), [Dockerfile](https://github.com/syncthing/syncthing/blob/main/Dockerfile).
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
  - `omen`: the Omen's Windows (`desktop-pc`, `192.0.2.11`), ID `BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB-BBBBBBB`. On homelab its address is `dynamic`, and it dials in from its own port 22000 (`"connected": true`, client `v2.1.7`). The extra connections from high ports are Syncthing v2's parallel connections.
  - `surface`: the Surface's Windows (`laptop-3`, `192.0.2.12`), ID `CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC-CCCCCCC`. Added on 2026-11-22 (follow-up 53) with `syncthing cli config devices add --device-id … --name surface`, address `dynamic`. It dials in from its port 22000 (`"connected": true`, client `v2.1.7`). The backup from before is `config.xml.bak-20261122-53`.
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
- **SyncTrayzor v2** (GermanCoding's fork), for Syncthing.
- **Tailscale.**

Every game is installed to `C:\Games\<Title>`, the same path on both laptops, and the Windows user name is the same on both. Each game's shortcut runs `ludusavi wrap --name "<title>" --force --ask-downgrade --gui -- "C:\Games\<Title>\<game>.exe"`. The steps for adding a VN and for switching laptops are in the [research note](../research/game-save-sync.md#adding-a-new-vn). Both laptops are set up (the Omen in follow-up 52, the Surface in 53).

**Usage reporting is off on every device**, as are discovery, relays and NAT traversal: `urAccepted` is `-1`. On 2026-11-22 it was found on (`3`) on all three ([incident](../incidents/2026-11-22-syncthing-usage-reporting-on.md)). On a new device, check it in the GUI under Settings → General, or read `<urAccepted>` from `config.xml` with a filter (`grep -o` / `Select-String`).

**The Omen's Windows** (set up 2026-11-22, follow-up 52, everything run as `alice`, bob's account):
- **SyncTrayzor** 2.2.0 (x64) is in `C:\Program Files\SyncTrayzor\`. It bundles Syncthing v2.1.7, at `%APPDATA%\SyncTrayzor\syncthing.exe`. The installer isn't code-signed, but its SHA-512 matched the release's `sha512sum.txt.asc`. Syncthing's home is `C:\Users\alice\AppData\Local\Syncthing\`, and its `config.xml` holds an API key, so filter it with `Select-String` for the tag you need.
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
- **`addgame` on the Omen** (2026-11-22): `addgame.cmd` and `ludusavi-setup-games.ps1` were copied from the repo's `tools/` to `C:\Tools\ludusavi\`. Their SHA-256 hashes match the repo's. Recopy both after changing them. Recopied on 2026-11-23 after the save-path change (`ca3732a`), and the hashes match again. The previous script is in `C:\Tools\ludusavi\ludusavi-setup-games.ps1.bak-20261123`. `Desktop\Add game.lnk` points at `addgame.cmd`, for dragging folders onto. `C:\Tools\ludusavi` was added to the user PATH. The old PATH is in `~\user-path.bak-20261122.txt`. Undo: `[Environment]::SetEnvironmentVariable('Path', (Get-Content "$HOME\user-path.bak-20261122.txt"), 'User')`, then delete the two files and the shortcut.
- **Retire the old copy when a game moves into `C:\Games`.** A copy left elsewhere, with its own shortcut, is played without Ludusavi ([2026-11-22](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)).
- **Only `alice` is set up.** Ludusavi's config, the wrapped shortcuts, the PATH entry and SyncTrayzor are all per account. Setting up `guest` (ShreyasJenner's account) is follow-up 66. It needs its own copy of the config, a bidirectional redirect `C:/Users/guest` ↔ `C:/Users/alice` for saves in the user profile, and copies of the shortcuts. Its backups sync only while alice is signed in too.

**The Surface's Windows** (`LAPTOP-3`, an Intel Surface Laptop 5, so x64 builds; set up 2026-11-22, follow-up 53, everything run as `alice`):
- **SyncTrayzor** 2.2.0 (x64) is in `C:\Program Files\SyncTrayzor\`, the same release as the Omen's. It bundles Syncthing v2.1.7. The installer's SHA-512 matched `sha512sum.txt.asc`. The downloaded installer was deleted afterwards. Syncthing's home is `C:\Users\alice\AppData\Local\Syncthing\`, with the GUI on `127.0.0.1:8384`. The backup of its first config is `config.xml.bak-20261122`.
- **Syncthing options**, set through the local REST API (`PATCH /rest/config/options`, with the API key read from `config.xml` and never printed): `globalAnnounceEnabled`, `localAnnounceEnabled`, `relaysEnabled`, `natEnabled` and `announceLANAddresses` are `false`, and `urAccepted` is `-1`. homelab is added at `tcp://192.0.2.10:22000`. There was no default folder to remove (verified 2026-11-22).
- **The `ludusavi` folder** is at `C:\GameSaves\ludusavi`: Send & Receive, shared with homelab only, no versioning. It synced 42 files (2.8 MB) within seconds.
- **Ludusavi** v0.31.0 is portable, at `C:\Tools\ludusavi\ludusavi.exe`. The zip's SHA-256 matched the GitHub release's digest. `%APPDATA%\ludusavi\config.yaml` matches the Omen's:
  - `backup.path` and `restore.path` are `C:/GameSaves/ludusavi`.
  - A `store: other` root `C:/Games` sits next to the auto-detected Steam and Microsoft roots. There's no Epic or Ubisoft here.
  - `manifest.secondary` is `C:/GameSaves/ludusavi/vn-manifest.yaml`.
  - Retention is 2 full and 5 differential.
  - The defaults it replaced are in `config.yaml.bak-20261122`. The file was edited by hand, and `ludusavi config show` read it back.
- **Games set up:** Hentai Prison, from the user's `HENTAI PRISON Update.zip`, extracted in `Downloads`. Its inner build folder `hp_fullmaster_20250701` was **moved** to `C:\Games\Hentai Prison`, so `HENPRI.exe` is at the top and no second copy exists (22 files, 6.65 GB). The zip was deleted afterwards (user, 2026-11-22). No copy of build `0701` is kept anywhere else, and `media/games/setups` has none. The game had never been started there. Its shortcut is `Desktop\Hentai Prison.lnk`: target `C:\Tools\ludusavi\ludusavi.exe`, the same `wrap` arguments as the Omen's, and Start in `C:\Games\Hentai Prison`. Its first launch was the wrapped one, which restored the Omen's 30 save files into `savedata`.
- **RimWorld** (set up 2026-11-22 with `ludusavi-setup-games.ps1 -Game RimWorld -Apply`, from an admin PowerShell). The GOG installer put it in `C:\Games\RimWorld`. Ludusavi's manifest knows it by its exact title: saves and config are in `<home>/AppData/LocalLow/Ludeon Studios/RimWorld by Ludeon Studios` (`Saves`, `Config`). It had never been run here, so the first wrapped launch had nothing to restore. Its first backup, `backup-20261123T073608Z`, was made when it quit (user, 2026-11-22). Its shortcut is `Desktop\RimWorld.lnk` → `wrap --name "RimWorld" … -- "C:\Games\RimWorld\RimWorldWin64.exe"`, Start in `C:\Games\RimWorld`. The installer's unwrapped `Public\Desktop\RimWorld.lnk` is in `~\ludusavi-retired-shortcuts-20261122\`. A "Run as administrator" flag on `RimWorldWin64.exe` was removed the same day ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)). Mods live in `C:\Games\RimWorld\Mods`, which isn't synced. Only the mod list in `Config\ModsConfig.xml` is, so both laptops need the same mods. Not set up on the Omen yet.
- **LeyLine** (set up 2026-11-23 with `ludusavi-setup-games.ps1 -Apply`, without admin):
  - **Files:** from the user's download, `Downloads\LeyLine-old.7z` (1.2 GB). Windows' `tar` (bsdtar 3.8.9) extracted it, because 7-Zip isn't installed. It held the same `LeyLine\` folder as the Omen's copy: 51 files, 1.88 GB. That folder was moved to `C:\Games\A Clockwork Ley-Line The Borderline of Dusk`, the same flattened path as the Omen's. The archive was deleted afterwards (user, 2026-11-23). No copy is kept anywhere else, and `media/games/setups` wasn't checked for one.
  - **Ludusavi:** the script found it by its normalized title, `A Clockwork Ley-Line: The Borderline of Dusk`. There were no saves here, and the Omen's 2 backups had already synced, so no backup was made. The first wrapped launch restores the newest one.
  - **Shortcut:** the folder has four exes (`CONFIG.exe`, `LEProc.exe`, `LeyLine.exe`, `leylinelauncher.exe`). `LeyLine.exe` was picked to match the Omen. The shortcut is `Desktop\A Clockwork Ley-Line The Borderline of Dusk.lnk`, Start in the game folder. There was no old shortcut to retire.
  - **First wrapped launch (2026-11-23):** it restored the Omen's 23 save files, then hung at a black screen. Two fixes followed ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)):
    - `LeyLine.exe` has `~ HIGHDPIAWARE` under `HKCU\…\AppCompatFlags\Layers`, because the Surface's 200% scaling makes its 1280×720 window too big for the screen.
    - The Surface's system locale was set to Japanese (code page 932) for the game's text, because the bundled Locale Emulator doesn't inject on build 26300. The Omen's system locale is Japanese too (Source: user, 2026-11-23; unverified), which is why the game's text is fine there. After the restart, the text read correctly (user, 2026-11-23). That wrapped run's backup, `backup-20261123T084045Z-diff`, reached homelab: 100% complete, no conflict files.
- **`addgame`** is installed (2026-11-22). `addgame.cmd` and `ludusavi-setup-games.ps1` were copied from the repo's `tools/` to `C:\Tools\ludusavi\`, so recopy both after changing them. `Desktop\Add game.lnk` points at `addgame.cmd`, for dragging folders onto. `C:\Tools\ludusavi` was added to the user PATH. The old PATH is in `~\user-path.bak-20261122.txt`. Undo: `[Environment]::SetEnvironmentVariable('Path', (Get-Content "$HOME\user-path.bak-20261122.txt"), 'User')`, then delete the two files and the shortcut.
- **No "Run as administrator"** on `ludusavi.exe` or on any game. Check with `Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'`, which should list no `RUNASADMIN` for them ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)).
- **The builds differ:** the Surface has `hp_fullmaster_20250701`, the Omen `…20250630`. Saves load both ways (switch test below). Moving the Omen to the same build keeps it that way for later patches, but isn't needed.
- **Switch test, 2026-11-22.** All three steps passed, with no Ludusavi dialog and no conflict files:
  1. On the Omen, a new save was made. It arrived on the Surface as `backup-20261123T065252Z-diff`.
  2. On the Surface, the wrapped launch restored it, and the Omen's save loaded. The new `save0016` reached homelab in `backup-20261123T065423Z-diff`, and `.stversions` kept each replaced `mapping.yaml`.
  3. Back on the Omen, `save0016` loaded.

## Incidents

- [2026-11-22: Syncthing usage reporting was on, on every device](../incidents/2026-11-22-syncthing-usage-reporting-on.md)

- [2026-11-22: the first Ludusavi test played the old copy of the game](../incidents/2026-11-22-ludusavi-test-played-old-game-copy.md)
- [2026-11-22: Ludusavi and RimWorld were set to run as administrator on the Surface](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)
- [2026-11-23: LeyLine hung at a black screen on the Surface, then showed garbled text](../incidents/2026-11-23-leyline-black-screen-on-surface.md)
