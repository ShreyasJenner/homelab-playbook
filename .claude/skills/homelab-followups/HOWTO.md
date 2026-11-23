# Open follow-ups: drafted commands

Drafted 2026-10-28 and untested; the numbers are those in [`FOLLOWUPS.md`](FOLLOWUPS.md). The sections are in priority order, and a section is deleted once its follow-up is done. The user decided against clean-up for 27 and 31, so those are optional.

## 1. Security

**4. Bind published ports to `127.0.0.1`, one stack at a time.** The monitoring stack is done (follow-up 10, 2026-11-03); the same `sed` worked there: `sed -i -E 's/- "\$\{([A-Z]+_HOST_PORT)\}:/- "127.0.0.1:${\1}:/' docker-compose.yml`, after a `cp -p` backup and followed by a `diff`. Stacks that write their port lines differently need their own edit. Nextcloud `8080` and Euro-Office `9917` can be included since 37 (2026-11-18): they call each other on the `office` network, and Funnel and Caddy use `localhost`. Ports: Nextcloud 8080, Euro-Office 9917, ntfy 10230, Gitea 8310/8312, Memos 9418, Mindwtr 6301/6302, Actual Budget 5006, Invidious 3000, Navidrome 4533, Kavita 5000, Jellyfin 8167 (TCP only), Redlib 8943/8941. Before starting, find callers that use the LAN IP (`-o` prints only the match, so no secrets):
```bash
sudo grep -rno '198\.51\.100\.10:[0-9]*' ~/docker --include='*.yml' --include='*.yaml' --include='.env' --include='*.ini' --include='*.json' --include='*.xml' 2>/dev/null | sort -u
```
Check each stack: its Caddy URL loads and its Kuma monitor stays green. When everything is done, the LAN-exposure incident can be resolved.

**16. Vaultwarden DOMAIN** (needed before adding a passkey or security key; TOTP 2FA is already on, follow-up 22). `grep -o 'DOMAIN=…'` found nothing on 2026-11-05, so it's probably YAML form.
```bash
cd ~/docker/vaultwarden
grep -n 'DOMAIN' docker-compose.yml .env        # DOMAIN lines only
nano <that file>                                # DOMAIN=https://vault.example.com
sudo docker compose up -d
sudo docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' vaultwarden | grep '^DOMAIN='
```

**18. Gitea URLs and 2FA.** `SSH_DOMAIN` defaults to `DOMAIN`, so pin it to `gitea` to keep the `git@gitea:` alias URLs working.
```bash
F=~/docker/gitea/gitea/gitea/conf/app.ini
sudo cp -p $F $F.bak-20261028
sudo nano $F     # [server]: ROOT_URL = https://gitea.example.com/ , DOMAIN = gitea.example.com , SSH_DOMAIN = gitea
sudo grep -n -E '^(ROOT_URL|DOMAIN|SSH_DOMAIN|SSH_PORT) ' $F    # app.ini holds secrets: grep only these
cd ~/docker/gitea && sudo docker compose restart gitea
```
Check: a push from the laptop works. Then 2FA under Settings → Security (HTTPS git would then need a token; SSH isn't affected).

**55. `guest`'s grant on `C:\Users\alice`** (the Omen's Windows, PowerShell as `alice`). Read-only first. It shows whether `guest` has the grant anywhere else, and whether any of `guest`'s shortcuts or config point into `alice`'s profile:
```powershell
& {
  icacls C:\Users\alice | Select-String guest
  Get-ChildItem C:\Users\alice -Recurse -Force -Directory -Depth 3 -ErrorAction SilentlyContinue | ForEach-Object { icacls $_.FullName 2>$null | Select-String 'guest:\(' | Where-Object { $_ -notmatch '\(I\)' } | ForEach-Object { "explicit: $_" } }
} 2>&1 | Tee-Object "$HOME\fu55-check.txt"
```
As `guest`, look for anything that uses `alice`'s files (prints only the matching file names):
```powershell
& { Get-ChildItem $HOME -Recurse -Force -File -Include *.lnk,*.json,*.ini,*.xml,*.config -ErrorAction SilentlyContinue | Select-String -SimpleMatch 'Users\alice' -List | Select-Object -ExpandProperty Path } 2>&1 | Tee-Object "$HOME\fu55-uses.txt"
```
The change (as `alice`). It rewrites the permissions on every file in the profile, so it takes a while:
```powershell
& {
  icacls C:\Users\alice /save C:\Users\alice\profile-acl.bak-YYYYMMDD.txt /t /c /q
  icacls C:\Users\alice /remove:g guest
  icacls C:\Users\alice; icacls C:\Users\alice\Desktop | Select-String guest
} 2>&1 | Tee-Object "$HOME\fu55-change.txt"
```
Check: no `guest` line on either. As `guest`, `Get-ChildItem C:\Users\alice` gives "Access is denied", and `ssh homelab` still works from both accounts. Undo: `icacls C:\Users /restore C:\Users\alice\profile-acl.bak-YYYYMMDD.txt /c`. `/save` on a folder stores paths relative to its parent, so the restore runs from `C:\Users`.

## 2. Backups

**47. The backup disk's loose plug.** Physical, nothing to run. Replace the USB 3.0 Micro-B cable, and relieve the strain on the connector (tape the cable to the case, or use a right-angle plug). After any move, run `lsblk -o NAME,MODEL,MOUNTPOINT`: both USB disks should be listed, and if `/mnt/backup-hdd` isn't mounted, `sudo mount /mnt/backup-hdd`. Check: after a reboot, the kernel log has two `USB HDD` lines: `sudo journalctl -k -b --no-pager | grep -c 'Product: USB HDD'` prints `2`.

**49. Backup disk space.** About 100 GiB a week (2026-11-15), so it's urgent: full around early December. **Bigger disk** (4 TB): plug it in, `sudo mkfs.ext4 -L backup4tb /dev/sdX1`, mount it at a temporary path, then, with the timer stopped (`sudo systemctl stop restic-docker-backup.timer`), run `sudo systemd-run --unit=repo-move rsync -aH /mnt/backup-hdd/restic-repo/ <tmp>/restic-repo/`. Then `touch <tmp>/.backup-drive`, put the new UUID in the `/mnt/backup-hdd` line of fstab (after a `cp -p` backup), remount, `$R check`, and start the timer again. Undo: the old disk and the fstab `.bak` are unchanged. **Stopgap:** `$R snapshots --compact` → `$R forget <ids of the old combined snapshots except the newest>` → `$R prune --dry-run` first, to see how much it frees. Read-only first:
```bash
df -h /mnt/backup-hdd | tail -1
R="sudo restic -r /mnt/backup-hdd/restic-repo --password-file /root/.config/restic/password"
$R stats --mode raw-data | tail -4
```
Simplest guard: before `restic backup` in the script, after a dated `cp -p` backup of it, add `u=$(df --output=pcent /mnt/backup-hdd | tail -1 | tr -dc 0-9); [ "$u" -ge 85 ] && log "WARNING: backup disk ${u}% full"`. A warning in the journal reaches nobody: follow-up 28 (done) only emails when the run exits non-zero. So either set `final_rc=1` when it fires, so the run still backs up but ends non-zero and the "restic nightly" check emails, or have the line send an ntfy message. Undo: restore the `.bak`.

**41. healthchecks.io timing:** in the healthchecks.io dashboard, open the Kuma heartbeat check and note Period and Grace. Kuma pings every 60 s, so a grace of about 10 minutes covers a normal backup with margin. Record the values on the Uptime Kuma page.

**5. The restic password.** Airplane-mode test: open Bitwarden offline and unlock with PIN or biometrics. Make a copy that doesn't depend on the server (for example on paper); `sudo cat /root/.config/restic/password` only while writing it down, and never paste it.

**30. Restore tests.**
```bash
sudo -i
R="restic -r /mnt/backup-hdd/restic-repo --password-file /root/.config/restic/password"
$R restore latest --target /root/restore-test --include /home/alice/docker/vaultwarden
sqlite3 /root/restore-test/home/alice/docker/vaultwarden/data/db.sqlite3 'pragma integrity_check; select count(*) from ciphers;'
RCLONE_CONFIG=/home/alice/.config/rclone/rclone.conf \
  restic -r rclone:backblaze:restic-backups --password-file /root/.config/restic/password dump latest /home/alice/docker/vaultwarden/docker-compose.yml | head
rm -r /root/restore-test; exit
```
Expect `ok`, and a count close to the number of vault items. For Nextcloud, follow `docs/runbooks/restoring-from-backup.md`.

**29. Disk health.**
```bash
sudo apt install smartmontools
lsblk -o NAME,SIZE,MODEL,MOUNTPOINT
sudo smartctl -H -d sat /dev/sda; sudo smartctl -H -d sat /dev/sdb; sudo smartctl -H /dev/nvme0n1
sudo smartctl -A -d sat /dev/sdb | grep -E 'Reallocated|Pending|Uncorrectable|Power_On_Hours'
```
The devices move between boots (the 4 TB disk is `sda` and the backup disk `sdb` since 2026-11-14), so match them by the `MODEL` column, not by the names above.

**48. NVMe errors on 2026-10-21** (after `smartmontools` from 29). Read-only:
```bash
for b in $(sudo journalctl --list-boots --no-pager | awk '{print $1}'); do echo "boot $b: $(sudo journalctl -k -b $b --no-pager 2>/dev/null | grep -c -E 'nvme0n1.*I/O Error|nvme nvme0: .*(timeout|reset|controller is down)')"; done
sudo journalctl -k -b -1 --no-pager | grep -E 'nvme nvme0' | head -10     # the reset or timeout around 2026-10-21 01:34
sudo smartctl -a /dev/nvme0n1 | grep -E -i 'overall-health|Critical Warning|Media and Data Integrity|Error Information Log Entries|Percentage Used|Unsafe Shutdowns'
```
If only that one boot has errors, and SMART shows `PASSED` with 0 media errors, record it as a one-off. Rising media errors, or resets in the current boot, mean the system disk needs a replacement plan: everything in `~/docker` lives on it, and only the nightly backup protects it.

**23. Invidious Postgres into `~/docker`** (or accept the risk: Invidious is used seldom).
```bash
cd ~/docker/invidious
cp -p docker-compose.yml docker-compose.yml.bak-20261028
grep -n 'postgresdata' docker-compose.yml
sudo docker compose stop
sudo mkdir postgresdata && sudo cp -a /var/lib/docker/volumes/invidious_postgresdata/_data/. postgresdata/
nano docker-compose.yml   # invidious-db: - ./postgresdata:/var/lib/postgresql/data ; drop postgresdata: under top-level volumes:
sudo docker compose up -d && sudo docker compose logs --tail 20 invidious-db
```
Check: log in, and the subscriptions are there. Once a backup has run, `sudo docker volume rm invidious_postgresdata`.

## 3. Maintenance

**67. Kavita's other reading profiles and Implicit profiles.** Read-only, on homelab. For each User profile, it lists the series it's bound to, their devices, and every Implicit profile that hides it on some device:
```bash
{
sudo python3 - "$HOME/docker/kavita/config/kavita.db" <<'EOF'
import sqlite3, json, sys
db = sqlite3.connect('file:%s?mode=ro' % sys.argv[1], uri=True)
name = lambda i: (db.execute("SELECT Name FROM Series WHERE Id=?", (i,)).fetchone() or ['?'])[0]
mode = {0: 'LeftRight', 1: 'UpDown', 2: 'Webtoon'}
imp = [(r[0], json.loads(r[1]), r[2], r[3]) for r in db.execute("SELECT Id, SeriesIds, DeviceIds, ReaderMode FROM AppUserReadingProfiles WHERE Kind=2")]
for pid, pname, sids, devs, rm in db.execute("SELECT Id, Name, SeriesIds, DeviceIds, ReaderMode FROM AppUserReadingProfiles WHERE Kind=1"):
    print(f'--- {pid} {pname}: {mode.get(rm)} devices {devs}')
    for s in json.loads(sids):
        print(f'  {s} {name(s)}')
        for i, isids, idevs, irm in imp:
            if s in isids: print(f'    hidden on devices {idevs} by implicit {i} ({mode.get(irm)})')
print('--- implicit profiles on series bound to no profile')
bound = {s for (x,) in db.execute("SELECT SeriesIds FROM AppUserReadingProfiles WHERE Kind=1") for s in json.loads(x)}
for i, isids, idevs, irm in imp:
    if not set(isids) & bound: print(f'  {i} {isids} {name(isids[0])} devices {idevs} {mode.get(irm)}')
print('--- devices: id | name | last seen')
for r in db.execute("SELECT Id, FriendlyName, LastSeenUtc FROM ClientDevice ORDER BY Id"): print(' | '.join(map(str, r)))
EOF
} 2>&1 | tee ~/fu67-check.txt
```
For each `hidden on devices … by implicit …` line, decide with the user which setting is wanted. Then, in Kavita's UI, use the series' ⋯ → Clear Reading Profile, then ⋯ → Set Reading Profile → the profile. Clearing also unbinds the series. Do the same for the device lists: clear the list unless the profile really is meant for one device. Implicit profiles on unbound series are the user's own per-series tweaks, so leave them alone unless one looks wrong. Stale devices (4, 5 and 6 on 2026-11-23) can be removed in Kavita's device settings, if 0.9.1.4 offers that. Check where first, and tell the user whether it does. Undo: set the profile and devices back as listed in `~/fu67-check.txt`.

**66. Ludusavi for `guest` on the Omen.** Read-only, in PowerShell **as `guest`**. It shows whether `guest` can write to the shared folders and the install-folder saves, where its `Documents` is, and what's set up already:
```powershell
& {
  whoami
  foreach ($p in 'C:\GameSaves\ludusavi', 'C:\Games') { $p; icacls $p | Select-String 'Authenticated Users|BUILTIN\\Users|guest' }
  Get-ChildItem C:\Games -Directory -Recurse -Depth 2 -Force -ErrorAction SilentlyContinue | Where-Object Name -match '^(savedata|saves?|save)$' | ForEach-Object { $_.FullName; icacls $_.FullName | Select-String 'Authenticated Users|BUILTIN\\Users|guest' }
  "Documents: " + [Environment]::GetFolderPath('MyDocuments')
  "own config: " + (Test-Path "$env:APPDATA\ludusavi\config.yaml")
  "alice's config readable: " + (Test-Path C:\Users\alice\AppData\Roaming\ludusavi\config.yaml)
  "PATH: " + (([Environment]::GetEnvironmentVariable('Path', 'User') -split ';') -match 'ludusavi')
  Get-ChildItem "$HOME\Desktop" -Filter *.lnk | Select-Object -ExpandProperty Name
} 2>&1 | Tee-Object "$HOME\fu66-check.txt"
```
Run `[Environment]::GetFolderPath('MyDocuments')` as `alice` too. If the two `Documents` paths differ by more than the user name (one is in OneDrive, say), a second redirect is needed for `Documents`. `(M)` or `(F)` for `Authenticated Users` or `Users` means `guest` can write. If a folder has neither, grant `guest` Modify on it as `alice` (`icacls <folder> /save <folder>.acl.bak-YYYYMMDD` first).

The change, as `guest`. If 55 is done already, first copy `config.yaml` to `C:\Users\Public\` as `alice`, and copy it from there:
```powershell
& {
  $d = "$env:APPDATA\ludusavi"; $f = "$d\config.yaml"
  if (Test-Path $f) { Copy-Item $f "$f.bak-YYYYMMDD" }
  New-Item -ItemType Directory -Force $d | Out-Null
  Copy-Item C:\Users\alice\AppData\Roaming\ludusavi\config.yaml $f
  [Environment]::GetEnvironmentVariable('Path', 'User') | Set-Content -Encoding utf8 "$HOME\user-path.bak-YYYYMMDD.txt"
  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ';C:\Tools\ludusavi', 'User')
  Copy-Item 'C:\Users\alice\Desktop\Add game.lnk', 'C:\Users\alice\Desktop\Hentai Prison.lnk', 'C:\Users\alice\Desktop\A Clockwork Ley-Line The Borderline of Dusk.lnk' "$HOME\Desktop\"
  Select-String -Path $f -Pattern 'path:|secondary|redirects' | Select-Object -ExpandProperty Line
} 2>&1 | Tee-Object "$HOME\fu66-change.txt"
```
Then add the redirect in Ludusavi's GUI (`C:\Tools\ludusavi\ludusavi.exe`, as `guest`): Other → Redirects → add one, kind **Bidirectional**, source `C:/Users/guest`, target `C:/Users/alice`. On backup it writes `guest`'s paths as alice's, so the backups match the ones made as `alice` on both laptops. On restore it maps them back. Check, as `guest`:
```powershell
& {
  Select-String -Path "$env:APPDATA\ludusavi\config.yaml" -Pattern 'kind:|source:|target:' | Select-Object -ExpandProperty Line
  C:\Tools\ludusavi\ludusavi.exe restore --preview "A Clockwork Ley-Line: The Borderline of Dusk" | Select-String -SimpleMatch 'Users\' | Select-Object -First 3
} 2>&1 | Tee-Object "$HOME\fu66-verify.txt"
```
The preview's paths should be under `C:\Users\guest\Documents\…`, not `alice`. Then launch LeyLine from `guest`'s wrapped shortcut, save, quit, and check that a new `backup-…` reached homelab (`ls -t /mnt/hdd-4tb/media/games/saves/ludusavi/'A Clockwork Ley-Line*'/ | head -3`) while alice was still signed in. Undo: `Remove-Item "$env:APPDATA\ludusavi\config.yaml"` (or put the `.bak` back), `[Environment]::SetEnvironmentVariable('Path', (Get-Content "$HOME\user-path.bak-YYYYMMDD.txt"), 'User')`, and delete the three copied shortcuts. Later games: `addgame` creates the wrapped shortcut only on the Desktop of the account that runs it, so copy it to the other account's Desktop.

**20/25. Redlib healthcheck.**
```bash
cd ~/docker/redlib && cp -p docker-compose.yml docker-compose.yml.bak-20261028
grep -n -A6 'healthcheck' docker-compose.yml
```
If the compose file has a `healthcheck:` block, delete it. If not (it comes from the image), add `healthcheck: { disable: true }` to both services. Then `sudo docker compose up -d`, and check that `sudo docker ps --filter name=redlib` shows no "(unhealthy)".

**33. Redlib on the published image** (after the home-IP block lifts; pairs well with 20/25, same file). Back up the compose file, set the anchor's `image:` to `quay.io/redlib/redlib:latest`, delete the `build:` block and both `pull_policy:` lines, then `sudo docker compose pull && sudo docker compose up -d`. Check: `sudo docker exec redlib-shreyas redlib --version` is 0.40.0 or later, and `curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8943/r/selfhosted` is `200`. Then `sudo docker image rm redlib-local:latest`, and update the service page's Updating section and the runbook (no more "never pull"). Undo: restore the `.bak`, then `build --no-cache` and `up -d`.

**34. CGNAT check** (no change, a fact to record). On the server, `curl -s https://ifconfig.me; echo`; in the ISP's app, the WAN/Internet IP. Compare them by eye and don't paste either one. The same means a public IPv4 (no CGNAT); a `100.64.x.x`–`100.127.x.x` WAN address means CGNAT.

**11. More Kuma monitors** (tick "Kuma Alert" on each):
- `https://drive.example.com/status.php`
- `https://gitea.example.com/api/healthz`
- `https://journal.example.com/healthz`
- `https://ntfyhub.example.com/v1/health`
- `https://grafana.example.com/api/health`
- `https://dasha.example.com`, `https://youtube.example.com`, `https://rla.example.com`
- `http://localhost:9917/healthcheck` (Euro-Office)

**26. Invidious:** `grep -n -E 'registration_enabled|popular_enabled' ~/docker/invidious/docker-compose.yml`, set both to `false` once all accounts exist, then `up -d`. Companion: add `reverse_proxy /companion* localhost:8282` above the existing `reverse_proxy` in the Caddyfile's `youtube` block, then validate and reload (`docs/services/caddy.md`). Optional: playback works today.

**32. Slim Nextcloud's server side.** Read-only pre-check first; it decides the rest:
```bash
cd ~/docker/nextcloud
grep -n -E 'image:|REDIS' docker-compose.yml
O="sudo docker exec -u www-data nextcloud_app php occ"
$O status | grep -E 'versionstring|maintenance'
$O config:system:get memcache.locking; $O config:system:get memcache.local; $O config:system:get redis
$O config:app:get core backgroundjobs_mode
$O app:list --enabled | grep -E 'richdocuments|onlyoffice|eurooffice'
sudo docker exec nextcloud_db mariadb --version
```
Then one change per block, in this order:
- **Pin the image** to the running major (`nextcloud:<major>`; pinning to the running version doesn't change it), and pin MariaDB to its running tag.
- **Redis:** add a `redis` service (`redis:7-alpine`, pinned) to the stack. Point Nextcloud at it with `$O config:system:set redis host --value=redis`, `... redis port --value=6379 --type=integer` and `$O config:system:set memcache.locking --value='\OC\Memcache\Redis'`. Check: `$O config:system:get memcache.locking`, then a `files:scan` of one user. Undo: `$O config:system:delete memcache.locking`, then remove the service.
- **Connectors:** `$O app:disable richdocumentscode` (and `richdocuments`, `onlyoffice`), only if the user agrees; the page says they're "kept on purpose". Undo: `app:enable`.
- **MariaDB 10.6 → 10.11** (only if the pre-check shows 10.6): do it after a fresh backup and a `mariadb-dump`. Add `MARIADB_AUTO_UPGRADE=1` to `nextcloud_db`, or run `mariadb-upgrade` after the tag change. Riskiest step: last, on its own day.

Check: Uptime Kuma green, a document opens in Euro-Office from the web and the iOS app, `occ status` clean. Background jobs should be `cron`; if not, decide separately.

**1. Reserve the LAN address:** blocked, no admin access to the router (2026-10-30), and no longer needed since 37 (2026-11-18).

**35. Detect a stuck Wi-Fi downlink.** Simplest first: an Uptime Kuma **Ping** monitor on `198.51.100.1`, retries 3, with "Kuma Alert" ticked. Kuma doesn't alert on latency alone, so also add a timer script, for example `/usr/local/sbin/wifi-rate-check.sh` every 5 minutes:
```bash
#!/bin/sh
# Alert when the router -> server Wi-Fi rate is stuck low (2026-10-30 incident)
r=$(iw dev wlp130s0 link | awk '/rx bitrate/{print int($3)}')
[ -n "$r" ] && [ "$r" -lt 50 ] && curl -s -d "homelab Wi-Fi rx bitrate ${r} Mbit/s; reconnect Wi-Fi" https://ntfyhub.example.com/<TOPIC>
```
`rx bitrate` is the rate of the last received frame, so it can dip briefly; alert only after two low readings in a row, or reconnect automatically (`nmcli connection down HomeWiFi; sleep 3; nmcli connection up HomeWiFi`) once the alert has proved reliable. The ntfy topic and token are in ntfy's config; don't print them. Check: the script stays quiet while `rx bitrate` is in the hundreds.

**43. ntfy alert when the lyrics fetch fails.** Create `/etc/systemd/system/lrcget-fetch-failed.service`:
```ini
[Unit]
Description=Alert: lrcget-fetch failed

[Service]
Type=oneshot
ExecStart=/usr/bin/curl -fsS -m 10 -H "Authorization: Bearer <NTFY_TOKEN>" -d "lrcget-fetch failed on homelab: journalctl -u lrcget-fetch" https://ntfyhub.example.com/<TOPIC>
```
Then add `OnFailure=lrcget-fetch-failed.service` under `[Unit]` in `lrcget-fetch.service`, and run `sudo systemctl daemon-reload`. The topic and token are in ntfy's config; don't print them, and keep the unit `chmod 600` since it holds the token. Check: `sudo systemctl start lrcget-fetch-failed.service` sends a push. Undo: remove the `OnFailure=` line and the unit, then `daemon-reload`.

**36. MagicDNS SERVFAIL on the server.** Read-only:
```bash
for n in manga.example.com example.com homelab.tail0000.ts.net; do echo "$n: $(dig @100.100.100.100 $n +tries=1 +time=3 | grep -o 'status: [A-Z]*')"; done
tailscale dns status 2>/dev/null | head -30
```
If every public name fails, the tailnet has no global nameserver or MagicDNS forwarding is broken: check DNS in the Tailscale admin console. If only `example.com` fails, look for a split-DNS entry for that domain.

**Low priority or optional:**
- 17: Mindwtr CORS origin → `https://task.example.com`, only if the browser app is used.
- 24: `UDP_HOST_PORT=7359` in `~/docker/jellyfin/.env`, only if LAN discovery is wanted.
- 27: delete the `ND_LISTENBRAINZ_*` lines in Navidrome's compose.
- 31: `rclone config delete onedrive`; `rclone backend lifecycle backblaze:restic-backups`.
- 8: Playbook work, not a host change. Check whether `docs/runbooks/media-libraries-empty-after-reboot.md` already covers it.

**44. The other mixed-tag albums.** For each album, run the Check block in `docs/runbooks/navidrome-album-split-or-disc-0.md` with `A`/`R` set (`A='i am whole'; R='glaston'`, `A='songs in the key'; R='stevie'`, `A='( )'; R='sigur'`), then apply that runbook's Fix for the cause it shows. For Stevie Wonder, look up the release in the files' `MUSICBRAINZ_ALBUMID` on MusicBrainz and set each disc-0 track's `DISCNUMBER` from it, instead of guessing. Take Care track totals, after a new dated backup of the folder:
```bash
D="/mnt/hdd-4tb/media/music/Drake - Take Care"
B=~/navidrome-fix-$(date +%Y%m%d); mkdir -p "$B"; cp -rp "$D" "$B/Drake - Take Care.bak-$(date +%Y%m%d)"
for f in "$D"/*.flac; do metaflac --remove-tag=TRACKTOTAL --remove-tag=TOTALTRACKS "$f"; metaflac --set-tag=TRACKTOTAL=20 --set-tag=TOTALTRACKS=20 "$f"; done
metaflac --show-tag=TRACKTOTAL "$D"/*.flac
```
Check: the runbook's two library-wide queries print nothing (or only editions that are separate on purpose). Undo: copy the `.flac` files back from the backup. Delete `~/navidrome-fix-20261114/` once everything looks right.

**46. Weekly mixed-tag audit.** `/usr/local/sbin/navidrome-tag-audit.sh` (`chmod 700`, it holds the token):
```sh
#!/bin/sh
# Weekly: albums Navidrome splits or shows a Disc 0 for (2026-11-14 incident)
q1="select album_artist||' - '||album||' (disc 0)' from media_file where missing=0 group by album_id having sum(disc_number=0)>0 and sum(disc_number>0)>0;"
q2="select album_artist||' - '||album||' (split)' from media_file where missing=0 group by lower(album_artist), lower(album) having count(distinct album_id)>1;"
out=$(docker exec navidrome sqlite3 -readonly /data/navidrome.db "$q1 $q2")
[ -n "$out" ] && curl -fsS -m 10 -H "Authorization: Bearer <NTFY_TOKEN>" -d "Navidrome albums with mixed tags:
$out" https://ntfyhub.example.com/<TOPIC>
exit 0
```
Run it from `navidrome-tag-audit.service` (`Type=oneshot`) and `navidrome-tag-audit.timer` (`OnCalendar=weekly`, `Persistent=true`), then `sudo systemctl daemon-reload && sudo systemctl enable --now navidrome-tag-audit.timer`. The topic and token are in ntfy's config; don't print them. An edition kept separate on purpose would alert every week, so add a `and album not in (...)` exclusion if one turns up. Check: `sudo systemctl start navidrome-tag-audit.service` sends a push while follow-up 44 is still open, and nothing after. Undo: `sudo systemctl disable --now navidrome-tag-audit.timer` and delete the three files.

**51. Web-player lyrics from `.lrc`.** Nothing to run until upstream ships it. After a Navidrome update, check the version, then read that release's notes on [GitHub releases](https://github.com/navidrome/navidrome/releases) for "lyrics" (and whether PR #5733 is merged):
```bash
{ sudo docker exec navidrome /app/navidrome --version; } 2>&1 | tee ~/nd-lyrics-51.txt
```
Then play Lupe Fiasco, *NAOMI* in Firefox (it has only a `.lrc`, and its `media_file.lyrics` is `[]`) and open the lyrics. If they show, mark 51 done and set the incident to resolved. No change, so no undo.

**50. Blank first pages in other Kavita series.** First check in Kavita whether Ctrl Alt Resign or Angel Densetsu has a white volume cover. If one does, list the first images in each CBZ, read-only (set `S` to the folder):
```bash
{
cd /mnt/hdd-4tb/media/manga && S="$PWD/$(ls -d 'Angel Densetsu'* | head -1)" && echo "S=$S"
find "$S" -name '*.cbz' -exec stat -c '%h %s %n' {} + | head -3
python3 -I - "$S" <<'PY'
import sys, zipfile, re, pathlib
IMG = re.compile(r'\.(jpe?g|png|webp)$', re.I)
def nat(s): return [int(t) if t.isdigit() else t.lower() for t in re.split(r'(\d+)', s)]
for p in sorted(pathlib.Path(sys.argv[1]).rglob('*.cbz'), key=lambda p: nat(p.name)):
    with zipfile.ZipFile(p) as z:
        i = sorted((i for i in z.infolist() if IMG.search(i.filename)), key=lambda i: nat(i.filename))
        print(p.name, '|', ' , '.join(f'{x.filename.rsplit("/",1)[-1]} {x.file_size} B crc {x.CRC:08x}' for x in i[:2]))
PY
} 2>&1 | tee ~/kavita-blank-50.txt
```
A small first image with the same CRC in every volume is a blank page. The change below is the one used for Lucky★Star. Set `NAME` to the blank page's file name and `BLANK` to its CRCs. It writes a new copy of each CBZ without that page and renames it into place. This block makes a dated copy first:
```bash
{
S='<folder, as printed above>'
B=~/kavita-blank-50.bak-YYYYMMDD
mkdir -p "$B" && find "$S" -name '*.cbz' -links 1 -exec cp -p -t "$B" {} +
python3 -I - "$S" <<'PY'
import sys, zipfile, os, copy, pathlib
NAME, BLANK = '000.jpg', {0x00000000}
for p in pathlib.Path(sys.argv[1]).rglob('*.cbz'):
    m = str(p); tmp = os.path.join(p.parent, '.' + p.name + '.tmp')
    with zipfile.ZipFile(m) as zin:
        drop = [i for i in zin.infolist() if i.filename.rsplit('/', 1)[-1] == NAME and i.CRC in BLANK]
        if len(drop) != 1: print('SKIP', p.name); continue
        with zipfile.ZipFile(tmp, 'w') as zout:
            for i in zin.infolist():
                if i is not drop[0]: zout.writestr(copy.copy(i), zin.read(i), compress_type=i.compress_type)
    with zipfile.ZipFile(tmp) as z:
        if z.testzip(): print('BAD, discarded', p.name); os.remove(tmp); continue
    os.chmod(tmp, os.stat(m).st_mode); os.replace(tmp, m); print('rewrote', p.name)
PY
} 2>&1 | tee ~/kavita-blank-50-fix.txt
```
Check: rerun the read-only block. Each first image should now be the real cover, and the link count should be 1. Undo: copy the files in `$B` back for a folder of its own files. If a phone or browser still shows white, clear its site data (Kavita page, Known issues).
