# Syncthing

```
Status:     live (since 2026-11-22; no devices paired yet)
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

Game saves follow the user between the two Windows laptops: the HP Omen, and the Surface (Windows since 2026-11-22, `laptop-3`; not paired yet, follow-up 53). [Ludusavi](https://github.com/mtkennerly/ludusavi) runs on each laptop. It restores a game's saves before each launch and backs them up into `C:\GameSaves\ludusavi` when the game exits. Syncthing keeps that folder the same on both laptops and on homelab. homelab is the always-on peer, because only one laptop is on at a time. It keeps staggered file versions, and its copy sits in `media/games/saves`, which restic backs up every night.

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
- **Folders:** none yet. The `ludusavi` folder, with path `/saves` and staggered versioning at upstream's default 365 days, gets created when the Omen is paired (follow-up 52).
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

Every game is installed to `C:\Games\<Title>`, the same path on both laptops, and the Windows user name is the same on both. Each game's shortcut runs `ludusavi wrap --name "<title>" --force --ask-downgrade --gui -- "C:\Games\<Title>\<game>.exe"`. The steps for adding a VN and for switching laptops are in the [research note](../research/game-save-sync.md#adding-a-new-vn). The Omen's setup is follow-up 52, and the Surface's is follow-up 53.
