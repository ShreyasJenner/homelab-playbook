# homelab

```
Status:     live
Role:       runs every service in the homelab
Hardware:   Lenovo IdeaCentre Tower 08IAS10 (firmware M5WKT1FA, 2026-01-20)
CPU:        Intel Core Ultra 5 225
RAM:        16 GB (15 GiB usable), 15 GiB swap
OS:         Debian 13 (trixie), kernel 6.12.95+deb13-amd64
Login:      alice, SSH on port 2207, key only
Tailnet:    homelab.tail0000.ts.net, 192.0.2.10
LAN:        198.51.100.10 (DHCP over Wi-Fi, not reserved)
Config:     ~/docker/<stack>/ (one Compose project per stack)
Verified:   2026-10-30
```

## What it's for

The home machine. Every service runs here as a Docker Compose stack, except [Sunshine](../services/sunshine.md), which runs on [the Surface](surface.md)'s Windows (since 2026-11-28). The other host is the Surface.

## Why this one

The original requirements were to run Vaultwarden, Jellyfin (or Plex), Nextcloud and Vikunja at the same time on something budget-friendly, quiet, with enough storage. The chat recommended mini PCs. Why the IdeaCentre tower was chosen instead isn't recorded.

## Disks

| Disk | Device | Mount | fstab options | Holds |
|---|---|---|---|---|
| Internal NVMe, 512 GB (476.9 GiB) | `nvme0n1` | `/`, `/boot/efi`, swap | default | the OS and `~/docker` (every stack's config and data) |
| 4 TB USB HDD (3.6 TiB) | `sda1` since the 2026-11-09 boot (`sdb1` before), ext4 | `/mnt/hdd-4tb` | `defaults,nofail,x-systemd.device-timeout=5min` (fsck pass 2) | `media/` (music, light novels, manga, web novels, books, TV shows, anime, movies) |
| Backup HDD, 1 TB (USB, 931.5 GiB) | `sdb1` since it was reseated on 2026-11-14 (`sda1` until 2026-11-09), ext4. **Its USB plug is loose** ([incident](../incidents/2026-11-09-backup-disk-missing-after-move.md), follow-up 47) | `/mnt/backup-hdd` | `defaults,nofail,x-systemd.device-timeout=10s` (fsck pass 0) | the restic repo (`restic-repo/`) and the `.backup-drive` marker file |

fstab mounts everything by UUID, so it doesn't matter which disk comes up as `sda` or `sdb`. There's no `x-systemd.automount`, so a USB disk that's plugged back in stays unmounted until `sudo mount <mountpoint>`.

**Disk health: all three disks are healthy** (SMART read for the first time on 2026-12-13, follow-up 29). Each one says `PASSED` and has an empty error log. No self-test has been run.

| Disk | Bad sectors or media errors | Power-on hours | Power cycles | Other |
|---|---|---|---|---|
| NVMe | 0 media errors | 1,424 | 48 | 1% used, 100% spare, 4.18 TB written, 18 unsafe shutdowns, 41 °C |
| 4 TB USB HDD | 0 reallocated, pending or uncorrectable | 2,142 | 8 | 2 power-off retracts, 42 °C |
| 1 TB backup disk | 0 reallocated, pending or uncorrectable | 2,372 | 521 | 291 power-off retracts (power cut while running), 29 °C |

To read it again, find the disk by its mountpoint, since `sda` and `sdb` can swap. The USB disks need `-d sat`; for the NVMe, leave it out and use `/dev/nvme0n1`:

```bash
d=/dev/$(lsblk -no PKNAME "$(findmnt -no SOURCE /mnt/backup-hdd)"); sudo smartctl -H -A -l error -d sat "$d"
```

`smartd` (`smartmontools.service`, Debian's default config) has watched all three disks since 2026-12-13, and doesn't wake a sleeping one. **Its alerts don't reach anyone yet**: it mails `root`, and no mail was set up with it, so a warning only shows in `sudo journalctl -u smartmontools` (follow-up 120). It looks for disks only when it starts, so after replugging a USB disk, run `sudo systemctl restart smartmontools`.

**The 4 TB disk's speed** (measured 2026-12-23). It only offers USB Bulk-Only Transport: its descriptors have no UAS alternate setting. So it runs on `usb-storage` with `queue_depth 1` (`nr_requests 2`, `mq-deadline`, `read_ahead_kb 128`, `max_sectors_kb 1024`). That's the drive's own limit, not a kernel quirk, and there's nothing to switch on. With nothing else running, a contiguous file reads at **80–93 MB/s**, whatever the read size or readahead. A file in many small pieces reads at **43 MB/s**. To see a file's pieces: `/usr/sbin/filefrag <file>`.

**The 4 TB disk's root reserve is 1%** (9,767,457 blocks, about 37 GiB), down from ext4's default 5% (48,837,286 blocks, 186 GiB) on 2026-11-24 with `tune2fs -m 1` (follow-up 70). The reserve is only usable by root, and every container writes as UID 1000, so on a media disk it was wasted space. Free space went from 1.1 to 1.3 TiB (68% → 66% used). Verified 2026-11-24. The same day's clean-up left it at **2.1 of 3.6 TiB (59%), 1.5 TiB free**. It deleted Twin Peaks, unneeded extras and six game installers (follow-up 70). Undo: `sudo tune2fs -m 5 "$(findmnt -no SOURCE /mnt/hdd-4tb)"`.

**The NVMe has stalled for about a minute four times** (2026-09-16, 10-11, 10-21 and 11-16), freezing every service until the kernel reset it. No data loss was seen, and SMART doesn't record the stalls. It's a known problem with this model, most likely in its power saving ([incident](../incidents/2026-09-16-nvme-stalls-for-a-minute.md), open; [runbook](../runbooks/server-freezes-for-a-minute.md)). Since 2026-12-13, `/etc/tmpfiles.d/nvme-power.conf` turns off the drive's sleep states (APST) and the PCIe link's L1 state at every boot. This is a trial, to be judged in mid-March 2027 (follow-up 48). Verified 2026-12-13.

**Docker won't start without the 4 TB disk.** `docker.service` has `RequiresMountsFor=/mnt/hdd-4tb`. Before that was added, the disk sometimes enumerated too late at boot and the containers started against the empty mountpoint on the NVMe. Now, if the disk doesn't mount, *every* service is down, not just the media ones. The backup disk isn't required.

**No SATA disk is attached** (verified 2026-12-04): the chipset's AHCI controller has ata5–ata8 enabled, all `SATA link down`. The board has one SATA data connector and the case one 3.5" bay, both free. Whether Lenovo fitted the bay's cables isn't known. A SAS drive needs an HBA, which this small case likely has no slot for, so buy SATA.

## Network

- **Wi-Fi only** (`wlp130s0`), DHCP from the ISP's router at `198.51.100.1`. NetworkManager manages the connection (`HomeWiFi`). The Ethernet port `enp131s0` can't be used: there's no space to run a cable to the router (user, 2026-10-30). `/etc/systemd/network/20-wired.network` exists but nothing uses it.
- **The Wi-Fi link** (verified 2026-10-30): Realtek `rtw89_8852be`, 5 GHz (5200 MHz), 80 MHz, Wi-Fi 6, 1200.9 Mbit/s each way when healthy. Signal is very strong, about `-31` to `-34 dBm` (the server is close to the router). Power save is on (NetworkManager's default). `iw` is installed for reading the rates: `iw dev wlp130s0 link`. **The router has twice got stuck sending to the server at 7.3 Mbit/s (HE-MCS 0)**, which makes everything slow as soon as traffic comes in. A Wi-Fi reconnect fixed it both times ([runbook](../runbooks/server-wifi-downlink-stuck-low.md); incidents [2026-10-30](../incidents/2026-10-30-server-wifi-downlink-stuck-at-mcs0.md) and [2026-12-19](../incidents/2026-12-19-server-wifi-downlink-stuck-at-mcs0-again.md)). The second time, it fell partway through a 4-day-old association, at about 02:20, and stayed stuck for almost eight hours, until the user reconnected.
- **The rate is watched** (follow-up 35, verified 2026-11-23). Every 5 minutes, `wifi-rate-check.timer` runs `/usr/local/sbin/wifi-rate-check.sh` as root. The script pings the router 5 times, so the reading comes from a fresh data frame, then reads `rx bitrate`. On the 2nd reading in a row under 50 Mbit/s (about 10 minutes), it sends "homelab Wi-Fi slow" to Kuma's ntfy topic, and it repeats the alert hourly while the rate stays low. It sends "back to normal" when the rate recovers. It only alerts; reconnecting is still done by hand. It posts to `http://localhost:10230`, not the public name, so the alert doesn't depend on DNS or Caddy.
  - **Where things are:** the units are `/etc/systemd/system/wifi-rate-check.{service,timer}`, and the count of low readings in a row is kept in `/var/lib/wifi-rate-check/low-count`.
  - **Secrets:** `/etc/wifi-rate-check.env` (root, `600`) holds `NTFY_TOKEN=<NTFY_TOKEN>`, a token labelled `wifi-rate-check` for `alice`, and `NTFY_TOPIC=<KUMA_TOPIC>`.
  - **Rates when healthy** (2026-11-23): 960–1200 Mbit/s, both idle and right after pings. An idle link doesn't give false alarms.
  - **Check:** `sudo journalctl -u wifi-rate-check.service -o cat | grep 'rx ' | tail`.
  - **To test the alert:** run `sudo mkdir -p /run/wrc-test` first. Then run `sudo systemd-run --pipe --wait -q -p EnvironmentFile=/etc/wifi-rate-check.env -E MIN=100000 -E STATE_DIRECTORY=/run/wrc-test /usr/local/sbin/wifi-rate-check.sh` twice; the second run sends the alert. A third run without `-E MIN=…` sends "back to normal".
  - **Undo:** `sudo systemctl disable --now wifi-rate-check.timer`, then `sudo docker exec ntfy ntfy token remove alice "$(sudo grep -o 'tk_[A-Za-z0-9]*' /etc/wifi-rate-check.env)"`, then remove the units, the script, the env file and `/var/lib/wifi-rate-check`.
- **There's no admin access to the router** (user, 2026-10-30), so nothing can be configured on it: no DHCP reservation, no port forwards. **UPnP IGD is on**, though, so any program on the LAN can open a port forward itself, without admin access ([Tailscale](../services/tailscale.md) sees it). What's mapped now hasn't been listed (follow-up 138).
- **Not behind CGNAT** (verified 2026-12-22, follow-up 34). The router's WAN IPv4, read over UPnP (`GetExternalIPAddress`), is the same address `curl -4 ifconfig.me` sees, and there's public IPv6 as well. The router is the ISP's router (MiniUPnPd at `http://198.51.100.1:5000/rootDesc.xml`). The CGNAT found in August 2026 was on the previous network. Output: `~/paste-out/fu34-*.txt`. The address itself isn't recorded; the ISP doesn't promise a fixed one.
- **The LAN address isn't reserved in the router** and can't be (see above), so it can change on any DHCP renewal. It changed once already (2026-09-12), which broke document editing. Since 2026-11-18 nothing depends on it: Nextcloud and Euro-Office call each other on the `office` Docker network, and the address is out of `trusted_domains` (follow-up 37).
- **DNS:** `/etc/resolv.conf` is a plain file with `nameserver 100.100.100.100` (Tailscale) and `nameserver 8.8.8.8`. `/etc/dhcpcd.conf` still has `nohook resolv.conf`, a leftover from the 2026-07-21 DNS fix; dhcpcd itself is inactive. On 2026-10-30, `100.100.100.100` answered `SERVFAIL` for a public name (`manga.example.com`), so public lookups on the server actually go to `8.8.8.8`.
- **[Tailscale](../services/tailscale.md)** gives the host its tailnet name and address. Under ADR 0004 every service is reached through Caddy on the tailnet, apart from three Tailscale Serve/Funnel entries:

  | Entry | Target | Exposure |
  |---|---|---|
  | `https://homelab.tail0000.ts.net:10000` | `http://localhost:8080` (Nextcloud) | public (Funnel) |
  | `https://homelab.tail0000.ts.net:8443` | `http://localhost:9917` (Euro-Office) | public (Funnel) |
  | `tcp://homelab.tail0000.ts.net:8313` | `tcp://localhost:8312` (Gitea SSH) | tailnet-only (Serve, TCP) |

- **[Caddy](../services/caddy.md)** runs in host network mode on `:80` and `:443` and routes `*.example.com` to `localhost:<port>`. `*.example.com` resolves to the server.

### Firewall (ufw)

Default deny incoming, allow outgoing, deny routed. Rules:

| Rule | Purpose |
|---|---|
| `2207/tcp` LIMIT | SSH |
| all traffic on `tailscale0` | the tailnet |
| `443/tcp on tailscale0` | Caddy |
| `443/tcp` from `172.16.0.0/24` | the [Gitea Actions runner](../services/gitea-runner.md) and its jobs reach Gitea through Caddy (since 2026-12-15; backup `/etc/ufw/user.rules.bak-20261215-runner`). It opens every Caddy route to jobs (follow-up 129) |
| deny `1080/tcp` (v6) | leftover, probably from an abandoned SOCKS/frp attempt |

The leftovers are recorded, not cleaned up. The exception is `3407/tcp` from `192.0.2.0/20`, Invidious's old Serve port, which was deleted on 2026-12-07 when Invidious was retired (backup `/etc/ufw/user.rules.bak-20261207`).

**ufw doesn't cover ports that Docker publishes.** Docker's own iptables rules come first, so a port published on `0.0.0.0` is reachable from the home LAN at `198.51.100.10:<port>`, bypassing Caddy and Tailscale. Host-network services (Caddy, Uptime Kuma, Homepage) are filtered correctly. So are Vaultwarden and the [monitoring stack](../services/monitoring.md) (since 2026-11-03), which bind `127.0.0.1`. See the open incident [Tailnet-only services are reachable from the home LAN](../incidents/2026-10-28-services-reachable-from-home-lan.md).

### SSH

Verified 2026-11-22 with `sshd -T`: sshd listens on `0.0.0.0:2207` and `[::]:2207`. It's key only (`pubkeyauthentication yes`, `passwordauthentication no`, `kbdinteractiveauthentication no`), with no `AllowUsers` or `AllowGroups`, and reads keys from `~/.ssh/authorized_keys`. There's no router port forward, so it's reached over the tailnet.

Keys in `~/.ssh/authorized_keys` (verified 2026-11-22, six keys; `ShreyasJenner@laptop-3` added 2026-11-26, and the list wasn't read back then). The user has two accounts on each machine, ShreyasJenner (dev) and bob (leisure), and each needs its own key and alias:

| Comment | Fingerprint | Device | Client side |
|---|---|---|---|
| `alice@laptop-2` | `SHA256:zzl2…` | the Omen's Linux (`laptop-2`) | not checked |
| `alice@laptop-2` | `SHA256:kldX…` | the Omen's Linux (`laptop-2`) | not checked |
| `alice@laptop-1` | `SHA256:1gCC…` | the Surface's Linux | `~/.ssh/id_homelab`, alias `homeserver`. The full host name is refused, because ssh doesn't try this key without the alias. |
| `guest@desktop-pc` | `SHA256:0PCg…` | the Omen's Windows, ShreyasJenner's account `guest` (since 2026-11-22) | `~/.ssh/id_ed25519_homelab`, alias `homelab` |
| `alice@desktop-pc` | `SHA256:C961…` | the Omen's Windows, bob's account `alice` (since 2026-11-22) | `~/.ssh/id_ed25519_homelab`, alias `homelab`; `.ssh` doesn't inherit the profile's permissions |
| `alice@LAPTOP-3` | `SHA256:BKHj…` | the Surface's Windows (`laptop-3`), bob's account `alice` (since 2026-11-22, follow-up 65) | `~/.ssh/id_ed25519_homelab`, alias `homelab`. The profile grants only `SYSTEM`, `Administrators` and `alice`, so `.ssh` keeps its inherited permissions. Added from `laptop-2` (backup `authorized_keys.bak-20261122-65`). |
| `ShreyasJenner@laptop-3` | `SHA256:U2/d…` | the Surface's Windows (`laptop-3`), ShreyasJenner's account `ShreyasJenner` (since 2026-11-26, follow-up 72) | `~/.ssh/id_ed25519_homelab`, alias `homelab`. The `.pub` went through `C:\Users\Public\ludusavi-handoff\` and was appended over alice's login (backup `authorized_keys.bak-20261126-shreyas`). Its first login accepted the host key `SHA256:SKyc…` and printed `alice` / `homelab`. |

**Which key is used from where:** sshd logs every key login with its source address and fingerprint, and the ssh journal goes back to 2026-07-18. `sudo journalctl -u ssh --no-pager | grep 'Accepted publickey' | grep -o 'from [0-9a-f.:]* .*SHA256:[A-Za-z0-9+/]*' | awk '{print $2, $NF}' | sort | uniq -c | sort -rn` counts them. On 2026-11-22 that showed that a fifth key, commented with the owner's Gmail address (`SHA256:7mfx…`), had never logged in, so it was removed (follow-up 54; backup `authorized_keys.bak-20261122-54`). An older key, `SHA256:w3G7…`, was used from `laptop-2` and the pre-move `203.0.113.x` network and is no longer installed.

**Adding a device** ([2026-11-22](../incidents/2026-11-22-omen-windows-no-ssh-key.md)): password login is off, so a new device can't install its own key. Generate an `ed25519` key on the device, under its own file name. On Windows, create `~/.ssh` first: `ssh-keygen` there doesn't create the folder. Taildrop the `.pub` to a device that already has access. From there, append it to `authorized_keys` after a dated backup, and check that `ssh-keygen -lf ~/.ssh/authorized_keys` lists every old key plus the new one. Before the new device's first login, compare the host key it's offered with `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` read over the existing login. On Windows, `ssh-keyscan` can't negotiate with this sshd, so read the `Server host key:` line from `ssh -v -o BatchMode=yes <alias> true` instead. A second account on a device counts as a new device ([2026-11-22](../incidents/2026-11-22-omen-bob-ssh-port-22.md)). On Windows, check that no other account has rights on its `~/.ssh` (`icacls $HOME\.ssh`), or ssh refuses the config. When something fails, see the runbook [Can't SSH into homelab](../runbooks/ssh-to-homelab-fails.md).

## Docker

Every stack is a Compose project in `~/docker/<stack>/`, with its config and data as bind mounts inside that folder. `~/docker` is what the nightly restic backup covers.

| Stack dir | Containers | Service pages |
|---|---|---|
| `actual-budget` | `actual-budget-actual_server-1` | [Actual Budget](../services/actual-budget.md) |
| `caddy` | `caddy` | [Caddy](../services/caddy.md) |
| `euro-office` | `euro-office` | [Euro-Office](../services/euro-office.md) |
| `gitea` | `gitea` | [Gitea](../services/gitea.md) |
| `gitea-runner` | `gitea-runner` | [Gitea Actions runner](../services/gitea-runner.md) (privileged, Docker-in-Docker; jobs' images in the named volume `gitea-runner_docker`) |
| `homepage` | `homepage-homepage-a-1`, `homepage-homepage-b-1` | [Homepage](../services/homepage.md) (one instance per User) |
| `jellyfin` | `jellyfin` | [Jellyfin](../services/jellyfin.md) |
| `kavita` | `kavita` | [Kavita](../services/kavita.md) |
| `lrcget` | `lrcget` | [LRCGET web](../services/lrcget.md) (plus `lrcget-fetch.timer` on the host) |
| `memos` | `memos` | [Memos](../services/memos.md) |
| `mindwtr` | `mindwtr-app`, `mindwtr-cloud` | [Mindwtr](../services/mindwtr.md) |
| `monitoring` | `grafana`, `prometheus`, `loki`, `alloy`, `node-exporter`, `cadvisor` | [Monitoring stack](../services/monitoring.md) |
| `navidrome` | `navidrome` | [Navidrome](../services/navidrome.md) |
| `nextcloud` | `nextcloud_app`, `nextcloud_db`, `nextcloud_redis` | [Nextcloud](../services/nextcloud.md) (plus `nextcloud-cron.timer` on the host) |
| `ntfy` | `ntfy` | [ntfy](../services/ntfy.md) |
| `syncthing` | `syncthing` | [Syncthing](../services/syncthing.md) (game saves; host network) |
| `telegraph` | `telegraph` | [Telegraph](../services/telegraph.md) (built from `~/src/telegraph` at a release tag) |
| `uptime-kuma` | `uptime-kuma` | [Uptime Kuma](../services/uptime-kuma.md) |
| `vaultwarden` | `vaultwarden` | [Vaultwarden](../services/vaultwarden.md) |

**Not on this host:** [Sunshine](../services/sunshine.md) (VN streaming to the iPhone) runs on [the Surface](surface.md)'s Windows, `laptop-3`. [ActivityWatch](../services/activitywatch.md) (VN play time) runs on the Surface's and the Omen's Windows; only its daily totals come here, through Syncthing's `playtime` folder.

**Leftovers in `~/docker`** (recorded, not cleaned up): stack folders for retired, evaluated or never-run services (`authentik` ([page](../services/authentik.md)), `collabora` ([page](../services/collabora.md)), `dailytxt`, `donetick` ([page](../services/donetick.md)), `invidious` ([page](../services/invidious.md); also its two named volumes, with the accounts), `maloja` ([page](../services/maloja.md)), `materialious` ([page](../services/materialious.md)), `onlyoffice` ([page](../services/onlyoffice.md)), `paperless-ngx` ([page](../services/paperless-ngx.md)), `redlib` ([page](../services/redlib.md)), `tududi`), `venv/`, `service-list.txt`, and a top-level `docker-compose.yml`. That file (2026-10-04) is only an `include:` list of stack compose files, `jellyfin/docker-compose.yml` among them. No Compose project uses it (`docker compose ls -a` shows every stack from its own folder, verified 2026-11-19), so editing a stack's own file is enough.

### Updating: `~/docker/stacks.sh`

The procedure is in the runbook [Updating containers](../runbooks/updating-containers.md).


```
sudo ./stacks.sh <command> [stack ...]
```

**Run it with `sudo`.** It calls `docker` itself, and `alice` isn't in the `docker` group (the group has no members, verified 2026-12-08). Without `sudo`, every stack fails with `permission denied while trying to connect to the docker API` ([2026-12-08](../incidents/2026-12-08-stacks-sh-docker-permission-denied.md)). It finds the stacks from its own folder (`ROOT` from `BASH_SOURCE`), so `$HOME` being `/root` under `sudo` doesn't matter.

Commands: `up` (`up -d`), `stop`, `down`, `restart` (doesn't pick up compose changes; use `up`), `pull`, `update` (`pull`, then `up -d`; after the loop, `docker image prune -f`), `ps`, `logs` (`-f --tail 50`), `list`. With no stack names it acts on the `DEFAULT_STACKS` list in the script. A stack that fails prints `!! <stack> failed` and the loop carries on; the exit code is 1 if anything failed.

Since 2026-10-30 (follow-up 12, verified that day), `DEFAULT_STACKS` holds every live stack (17, with `gitea` and `vaultwarden` added; `materialious` is commented out). `lrcget` was added on 2026-11-03, making 18, and `syncthing` on 2026-11-22, making 19. `invidious` and `redlib` were commented out on 2026-12-07, when both were retired, making 20. `telegraph` was added on 2026-12-15 (backup `stacks.sh.bak-20261215-telegraph`), and `gitea-runner` after it the same day (backup `stacks.sh.bak-20261215-runner`), making 22. The same day, unused images (51 GB) and build cache (20 GB) were pruned: `/` went from 170 GB to 104 GB used. The leftover stack folders above no longer have images.

Nothing runs it on a schedule, and the nightly backup only stops and starts containers, so images change only when it's run by hand (verified 2026-12-04, [incident](../incidents/2026-12-04-containers-never-updated-by-backup.md)). On that day, the last broad update had been about 2026-10-30. The next was on 2026-12-08 (follow-up 101): every default stack except `syncthing`, plus a Caddy rebuild ([versions](../runbooks/updating-containers.md#last-run-2026-12-08-follow-up-101)).

Known gaps in the script:
- Almost every image follows `latest` (Gitea, Jellyfin `:12`, Nextcloud `:35`, its MariaDB `:10.6` and its Redis `:8-alpine` are pinned), so an update can pull a release with breaking config changes.
- Caddy is `build: .`, so `update` doesn't rebuild it ([runbook](../runbooks/updating-containers.md#run)).
- The prune only takes dangling images. Images of stacks that were stopped for good stay until `sudo docker image prune -a`.

### Backups

A systemd timer runs `/usr/local/sbin/restic-docker-backup.sh` as root at about 02:30 (details on the [Restic page](../services/restic.md)). It stops every stack, backs up `~/docker` to the restic repo on `/mnt/backup-hdd`, and starts the stacks again. Then it backs up media folders from the 4 TB disk with everything running, and mirrors the repo to Backblaze B2. **Services, monitoring included, are down for about 1–2 minutes every night** (1 min 37 s on 2026-11-02). Until follow-up 40 (done 2026-11-02), the media was read with the stacks stopped too, so a lot of new media could keep everything down much longer (1 h 15 min on 2026-11-01).

## Tools on the host

Outside Docker, since 2026-11-13 (details on the [Kavita page](../services/kavita.md)):

- **The repo's tools** (`make-cbz` and `epub-drop-sets` since 2026-11-23) are copied into `~/tools/` and linked into `~/.local/bin`.
- **`mkvtoolnix`** (Debian's package, since 2026-11-22): `mkvmerge` and `mkvextract`, used to join a two-part episode and to read MKV subtitle headers.

### Block output: `~/paste-out/`

Since 2026-12-17 (follow-up 131), paste blocks write their output to `~/paste-out/`. All earlier output is there too:
- **The 15 loose `*.txt` in `~`** (`fu123-*`, `gitea-runner-*`), listed in `paste-out/moved-from-home.txt`.
- **All 387 files from `~/scripts-outputs/`.** The user had made that folder by hand and filed older output there (user, 2026-12-17). It's listed in `paste-out/moved-from-scripts-outputs.txt`, and the emptied folder was removed.

So the output files (`fu*.txt`, `*-precheck.txt`, the `.bak-*`, `.tsv` and `.json` records…) that pages name as `~/…`, or that were in `~/scripts-outputs/`, are in `~/paste-out/` now. That includes the records follow-up 102 deletes, and the manifests that some undos read. The one other loose file, `gitea-runner-config-default.yaml`, went to `~/docker/gitea-runner/config-default.yaml` ([Gitea runner](../services/gitea-runner.md)), so `~` holds only folders. Verified 2026-12-17.

Undo:
- the loose files: `while IFS= read -r b; do mv -n -- "$HOME/paste-out/$b" ~/; done < ~/paste-out/moved-from-home.txt`
- `scripts-outputs`: `mkdir -p ~/scripts-outputs; while IFS= read -r b; do mv -n -- "$HOME/paste-out/$b" ~/scripts-outputs/; done < ~/paste-out/moved-from-scripts-outputs.txt`
- the runner's example config: `mv -n -- ~/docker/gitea-runner/config-default.yaml ~/gitea-runner-config-default.yaml`

## Gaps

- Docker log rotation has been configured since 2026-10-28: `/etc/docker/daemon.json` sets `json-file` with `max-size 10m` and `max-file 3`. It applies only to containers created after it. The last uncapped ones (22) were recreated on 2026-11-15 (follow-up 15), and `docs/runbooks/loki-storage-check.sh` lists any that are left: none, verified 2026-11-15. The trigger was Loki's own debug log reaching 38 GB ([incident](../incidents/2026-10-28-loki-debug-logging-filled-disk.md)).

## Runbooks

- [A service URL returns 502 or closes the connection](../runbooks/service-url-returns-502.md)
- [Names don't resolve: MagicDNS and the host's DNS](../runbooks/names-dont-resolve.md)
- [Media libraries are empty, or nothing runs, after a reboot](../runbooks/media-libraries-empty-after-reboot.md)
- [A compose or `.env` change didn't take effect](../runbooks/compose-change-didnt-take-effect.md)
- [Updating containers](../runbooks/updating-containers.md)
- [The nightly backup failed](../runbooks/backup-failed.md)
- [The nightly backup took long](../runbooks/backup-took-long.md)
- [Restoring from the backup](../runbooks/restoring-from-backup.md)
- [Can't SSH into homelab](../runbooks/ssh-to-homelab-fails.md)
- [homelab freezes for about a minute](../runbooks/server-freezes-for-a-minute.md)

## Incidents

- [2026-09-16: the NVMe stalled for about a minute, four times](../incidents/2026-09-16-nvme-stalls-for-a-minute.md) (open)
- [2026-11-22: bob's Windows account on the Omen couldn't SSH in: it had no SSH config](../incidents/2026-11-22-omen-bob-ssh-port-22.md) (resolved)
- [2026-11-22: the Omen's Windows couldn't SSH in: it had no key on the server](../incidents/2026-11-22-omen-windows-no-ssh-key.md) (resolved)
- [Tailnet-only services are reachable from the home LAN](../incidents/2026-10-28-services-reachable-from-home-lan.md) (open)
- [2026-10-30: everything slow under heavy traffic: the router sent to the server at 7.3 Mbit/s](../incidents/2026-10-30-server-wifi-downlink-stuck-at-mcs0.md) (resolved)
- [Euro-Office broken after switching it to Funnel](../incidents/2026-10-28-euro-office-broken-after-funnel-switch.md) (resolved)
- [2026-09-10: server offline after moving to a new network](../incidents/2026-09-10-server-offline-after-network-move.md) (resolved)
- [2026-07-21: Tailscale and dhcpcd fought over the server's DNS](../incidents/2026-07-21-server-dns-fight-with-dhcpcd.md) (resolved)
- [2026-10-02: media libraries empty after the HDD mounted late](../incidents/2026-10-02-media-libraries-empty-after-late-hdd-mount.md) (resolved)
- [2026-10-04: `stacks.sh` found no compose files](../incidents/2026-10-04-stacks-sh-no-compose-file-found.md) (resolved)
- [2026-10-11: HDD not mounted after the automount test](../incidents/2026-10-11-hdd-not-mounted-after-automount-test.md) (resolved)
