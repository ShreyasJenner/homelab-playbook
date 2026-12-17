# Open follow-ups: drafted commands

Drafted 2026-10-28 and untested; the numbers are those in [`FOLLOWUPS.md`](FOLLOWUPS.md). The sections are in priority order, and a section is deleted once its follow-up is done.

## 1. Security

**4. Bind published ports to `127.0.0.1`, one stack at a time.** The monitoring stack is done (follow-up 10, 2026-11-03); the same `sed` worked there: `sed -i -E 's/- "\$\{([A-Z]+_HOST_PORT)\}:/- "127.0.0.1:${\1}:/' docker-compose.yml`, after a `cp -p` backup and followed by a `diff`. Stacks that write their port lines differently need their own edit. Nextcloud `8080` and Euro-Office `9917` can be included since 37 (2026-11-18): they call each other on the `office` network, and Funnel and Caddy use `localhost`. Ports: Nextcloud 8080, Euro-Office 9917, ntfy 10230, Gitea 8310/8312, Memos 9418, Mindwtr 6301/6302, Actual Budget 5006, Navidrome 4533, Kavita 5000, Jellyfin 8167 (TCP only). Before starting, find callers that use the LAN IP (`-o` prints only the match, so no secrets):
```bash
sudo grep -rno '198\.51\.100\.10:[0-9]*' ~/docker --include='*.yml' --include='*.yaml' --include='.env' --include='*.ini' --include='*.json' --include='*.xml' 2>/dev/null | sort -u
```
Check each stack: its Caddy URL loads and its Kuma monitor stays green. When everything is done, the LAN-exposure incident can be resolved.

**112. Grants to groups and owners in the other laptop profiles.** Follow-up 111 found two kinds of opening in guest's profile on the Omen that an SID count misses: an entry of its own for `BUILTIN\Users` (Desktop had Modify), and objects owned by the other account, whose owner can rewrite their ACLs (incident `docs/incidents/2026-12-10-guest-desktop-open-to-alice.md`). Follow-up 55 checked only `guest`'s SID in `alice`'s profile. Scan three profiles: `alice`'s on the Omen (other account `guest`), and on the Surface both `alice`'s (other `ShreyasJenner`) and `ShreyasJenner`'s (other `alice`). Run the scan in each account on its own profile, unelevated, with `$other` set. It's read-only and prints only paths and entries. Save it as a `.ps1` file and run it with `& '<path>'`: pasting can break a long block (runbook `docs/runbooks/paste-block-ran-nothing.md`).
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $other = '<other account>'
  "== $(whoami) on $env:COMPUTERNAME, profile $env:USERPROFILE, other account $other"
  $os = (New-Object Security.Principal.NTAccount $other).Translate([Security.Principal.SecurityIdentifier]).Value
  $pat = $os + ')'
  $tmp = "$env:USERPROFILE\fu112-acl.txt"
  icacls $env:USERPROFILE /save $tmp /t /c /q 2>$null | Out-Null
  $b = Get-Content $tmp -Encoding Unicode
  Remove-Item $tmp
  $no = @($b | Select-String -SimpleMatch $pat).Count
  "paths saved: $($b.Count / 2), with $other's SID: $no"
  "== allow entries of their own for Users, Authenticated Users, Everyone, INTERACTIVE or $other"
  $hits = @{}
  for ($k = 0; $k -lt $b.Count - 1; $k += 2) {
    foreach ($m in [regex]::Matches($b[$k+1], '\(A;([^;]*);([^;]*);[^;]*;[^;]*;([^)]*)\)')) {
      if ($m.Groups[1].Value -match 'ID') { continue }
      if ($m.Groups[3].Value -notin @('BU', 'AU', 'WD', 'IU', $os)) { continue }
      $key = "$($m.Groups[3].Value) $($m.Groups[2].Value)"
      if (-not $hits[$key]) { $hits[$key] = New-Object System.Collections.ArrayList }
      [void]$hits[$key].Add($b[$k])
    }
  }
  foreach ($key in $hits.Keys) { "$key : $($hits[$key].Count) paths, e.g."; $hits[$key] | Select-Object -First 8 | ForEach-Object { "    $_" } }
  "== owned by $other"
  $cur = ''; $n = 0
  cmd /c "dir /s /q /a `"$env:USERPROFILE`"" 2>$null | ForEach-Object {
    if ($_ -match '^ Directory of (.*)$') { $cur = $Matches[1] }
    elseif ($_ -match ('\\' + [regex]::Escape($other) + '\s+(.+)$') -and $Matches[1] -ne '..') { $n++; if ($n -le 25) { "$cur | $($Matches[1])" } }
  }
  "owned by ${other}: $n"
} 2>&1 | Tee-Object "$HOME\paste-out\fu112-1-scan.txt"
```
Expected noise, left alone in 111: `AU`/`WD` on `AppData\Local\Packages\*\AC\…` (app containers), `BU` read on `AppData\Local\Microsoft\Windows\SFAP` and on a per-user VS Code install, and `WD` read on `.ssh\*.pub`. Anything else with write rights (`M`, `F`, `FA`, `GA`, `0x1301bf`), any entry for `$other`, and any object `$other` owns is an opening. The change is follow-up 111's block 6: elevated, `icacls <path> /save` backups of each folder plus a list of the owned paths, then `icacls <path> /remove:g *S-1-5-32-545` (Users), `*S-1-5-11` (Authenticated Users), `*S-1-1-0` (Everyone) or `*S-1-5-4` (INTERACTIVE), and `icacls <path> /setowner <account> /q` for each owned path. Ask before changing an app's own folder (Riot, Cheat Engine and the like). Check: as `$other`, unelevated, through AcctBridge or signed in, each path is "Access is denied", and the owner of the profile still reads it. Undo: `icacls <parent> /restore <backup> /c` from the folder's parent, and `/setowner <other account>` from the list.

## 2. Backups

**47. The backup disk's loose plug.** Physical, nothing to run. Replace the USB 3.0 Micro-B cable, and relieve the strain on the connector (tape the cable to the case, or use a right-angle plug). After any move, run `lsblk -o NAME,MODEL,MOUNTPOINT`: both USB disks should be listed, and if `/mnt/backup-hdd` isn't mounted, `sudo mount /mnt/backup-hdd`. Check: after a reboot, the kernel log has two `USB HDD` lines: `sudo journalctl -k -b --no-pager | grep -c 'Product: USB HDD'` prints `2`.

**41. healthchecks.io timing:** in the healthchecks.io dashboard, open the Kuma heartbeat check and note Period and Grace. Kuma pings every 60 s, so a grace of about 10 minutes covers a normal backup with margin. Record the values on the Uptime Kuma page.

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

**48. The NVMe's stalls: judge the trial** (homelab, in mid-March 2027, or after any freeze). Read-only: run the Check block in `docs/runbooks/server-freezes-for-a-minute.md`. Before the trial it lists four stalls, the last on 2026-11-16.
- **No line after 2026-12-13, and the fix is active (`0`, `0`, `ASPM Disabled`):** resolve the incident, and keep `/etc/tmpfiles.d/nvme-power.conf`.
- **A stall after 2026-12-13 with the fix active:** power saving isn't the cause. Undo the change (in the incident), then look for a Lenovo firmware update for the NVMe, see whether the bug report has a fix, or plan a replacement drive.
- **The fix isn't active:** it didn't survive a reboot. Fix that first, and restart the three months.

**120. Send `smartd`'s disk alerts to ntfy** (homelab). Read-only first: how Debian's runner calls its scripts, and whether a mail program exists.
```bash
cat /usr/share/smartmontools/smartd-runner; ls -l /etc/smartmontools/run.d/; command -v mail sendmail || echo "no mail program"
sudo grep -o -E '^[A-Z_]+=' /etc/wifi-rate-check.env     # names only, it holds a token
```
Then, if the runner runs every script in `/etc/smartmontools/run.d/`, add one there (executable, no dot in the name) that posts `$SMARTD_MESSAGE` to Kuma's ntfy topic through `http://localhost:10230`. Give it its own token and env file, like the Wi-Fi alert (`docs/hosts/homelab.md`). Test it by adding `-M test` to the `DEVICESCAN` line of `/etc/smartd.conf` (after a `cp -p` backup) and restarting `smartmontools`, which should send one test alert per disk. Then restore the file and restart again. Undo: remove the script, the env file and the token.

**71. A bigger backup disk** (4 TB), once the script's 85% warning fires. Read-only first: `df -h /mnt/backup-hdd | tail -1`, then `lsblk -o NAME,SIZE,MODEL,LABEL,MOUNTPOINT` to find the new disk. Plug it in, `sudo mkfs.ext4 -L backup4tb /dev/sdX1` (check the device twice: `sdX` changes between boots), and mount it at a temporary path. With the timer stopped (`sudo systemctl stop restic-docker-backup.timer`), run `sudo systemd-run --unit=repo-move -p RequiresMountsFor=/mnt/backup-hdd rsync -aH /mnt/backup-hdd/restic-repo/ <tmp>/restic-repo/`. Then `touch <tmp>/.backup-drive`, put the new UUID in the `/mnt/backup-hdd` line of fstab (after a `cp -p` backup), remount, run `$R check`, and start the timer again. Undo: the old disk and the fstab `.bak` are unchanged. Keep the old disk untouched until a nightly run on the new one has passed.

**95. The fixed `addgame`, `removegame` and `sunshine-sync-apps.ps1` on the Omen** (the Surface is done; as `alice`, not elevated). Push this repo and pull the Omen's clone first. Fill in the clone's path. It backs up each installed script to `.bak-<date>`, copies the clone's over it, and dry-runs both tools on Tsukihime's shortcut:
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $repo = "$HOME\<path to the clone>\homeserver-repo\tools"
  $t = 'C:\Tools\ludusavi'
  if (-not (Test-Path -LiteralPath "$repo\ludusavi-setup-games.ps1")) { "STOPPED: not found: $repo"; return }
  if (-not (Select-String -LiteralPath "$repo\ludusavi-setup-games.ps1" -Pattern 'function Get-WrapInfo' -Quiet)) { 'STOPPED: the clone has no fix yet: pull it first'; return }
  foreach ($f in 'ludusavi-setup-games.ps1', 'ludusavi-remove-game.ps1', 'sunshine-sync-apps.ps1') {
    $dst = "$t\$f"; $bak = "$dst.bak-$(Get-Date -Format yyyyMMdd)"
    if (-not (Test-Path -LiteralPath $dst)) { "$f  not installed here: skipped"; continue }
    if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $dst -Destination $bak }
    Copy-Item -LiteralPath "$repo\$f" -Destination $dst -Force
    $r = (Get-FileHash -LiteralPath "$repo\$f").Hash; $i = (Get-FileHash -LiteralPath $dst).Hash
    '{0}  installed {1}  repo {2}  match={3}' -f $f, $i.Substring(0, 12), $r.Substring(0, 12), ($r -eq $i)
  }
  '--- check: dry runs on Tsukihime (wraps its own script)'
  powershell -NoProfile -ExecutionPolicy Bypass -File "$t\ludusavi-remove-game.ps1" "$HOME\Desktop\Tsukihime.lnk" 2>&1 | Select-String 'Title:|isn''t in' | ForEach-Object { $_.Line }
  powershell -NoProfile -ExecutionPolicy Bypass -File "$t\ludusavi-setup-games.ps1" tsukiweb-public 2>&1 | Select-String 'Title:|Already set up|Create:' | ForEach-Object { $_.Line }
} 2>&1 | Tee-Object "$HOME\paste-out\fu95-5-omen.txt"
```
Want: `match=True` for each installed script, `Title:    tsukiweb-public (from the wrapped shortcut)` from `removegame`, and `Already set up` from `addgame`. Undo: copy each `.bak-<date>` back over its script. The new `sunshine-sync-apps.ps1` also brings cover art (130): afterwards, put a 600×900 `cover.png` in each VN's folder and run the sync with `-Apply` (`docs/services/sunshine.md` § One app per VN). `guest`'s RimWorld shortcut can only be checked from that account, because the Omen's AcctBridge runs the other way (`guest` → `alice`): there, `removegame` dry-run on `$HOME\Desktop\RimWorld.lnk` should say `RimWorld (from the wrapped shortcut)`.

**96. Ludusavi upstream report.** Check first whether a release after v0.31.0 changed `is_downgraded_backup` (`src/scan/preview.rs`) or `ScannedFile::effective` (`src/scan/saves.rs`), and search the issues for "redirect downgrade". Repro, without touching real backups (any account, PowerShell):
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $t = "$env:TEMP\ludusavi-repro"; New-Item -ItemType Directory -Force "$t\cfg", "$t\backup", "$t\game\Saves" | Out-Null
  # config.yaml in $t\cfg: backup.path and restore.path = $t\backup; a customGames entry "ReproGame" with file "$t/game/Saves/*";
  # a redirect, kind bidirectional, source "$t/game", target "C:/DoesNotExist/game"
  Set-Content "$t\game\Saves\a.sav" 1
  C:\Tools\ludusavi\ludusavi.exe --config "$t\cfg" backup --force ReproGame
  Start-Sleep 2; Set-Content "$t\game\Saves\a.sav" 2
  C:\Tools\ludusavi\ludusavi.exe --config "$t\cfg" backup --ask-downgrade ReproGame   # expect: asks "backup is newer", though a.sav is newer
} 2>&1 | Tee-Object "$HOME\paste-out\fu95-repro.txt"
```
File it with the output, the version, and the two functions quoted. Delete `$env:TEMP\ludusavi-repro` afterwards.

**102. A hand-found cover** (homelab, change). Upload the image to the server first (for example `scp cover.jpg homelab:~/`), then:
```bash
mkdir -p ~/paste-out; {
d="/mnt/hdd-4tb/media/music/A Silver Mt. Zion/“This Is Our Punk‐Rock,” Thee Rusted Satellites Gather + Sing, (2003)"
ls "$d" | grep -iE '^(cover|folder|front)\.' && echo 'STOP: a cover file already exists'
file -b ~/cover.jpg | grep -q JPEG && install -m 644 ~/cover.jpg "$d/cover.jpg"
file -b "$d/cover.jpg"
# Undo: rm "$d/cover.jpg"
} 2>&1 | tee ~/paste-out/fu102-cover.txt
```
Then Quick scan in Navidrome. The folder name uses curly quotes and a non-ASCII hyphen: if `ls "$d"` fails, use `find /mnt/hdd-4tb/media/music/"A Silver Mt. Zion" -maxdepth 1 -type d`. The cleanup, once nothing is missed:
```bash
rm -r ~/navidrome-fix-20261205; rm ~/paste-out/covers-before-20261205.txt ~/paste-out/covers-after-20261205.txt ~/paste-out/cover-sizes-20261205.txt ~/paste-out/audio-touched-20261205.txt
```

**118. The wait script's lock on the Omen** (the Surface is done; as `alice`, not elevated). Push this repo and pull the Omen's clone first. Fill in the clone's path. The first output line also answers 121:
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $src = "$HOME\<path to the clone>\homeserver-repo\tools\ludusavi-wait-game.ps1"
  $dst = 'C:\Tools\ludusavi\ludusavi-wait-game.ps1'
  $bak = "$dst.bak-$(Get-Date -Format yyyyMMdd)"
  "Smart App Control: $((Get-MpComputerStatus).SmartAppControlState)"
  if (@(Get-Process -Name ludusavi -ErrorAction SilentlyContinue).Count) { 'STOPPED: a wrapped game is running, quit it first'; return }
  if (-not (Test-Path -LiteralPath $src)) { "STOPPED: not found: $src"; return }
  if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $dst -Destination $bak }
  Copy-Item -LiteralPath $src -Destination $dst -Force
  "repo:      $((Get-FileHash -LiteralPath $src).Hash)"
  "installed: $((Get-FileHash -LiteralPath $dst).Hash)"
  "lock lines in the installed copy: $(@(Select-String -LiteralPath $dst -Pattern 'New-Object System.Threading.Mutex').Count)"
} 2>&1 | Tee-Object "$HOME\paste-out\fu118-5-omen.txt"
```
Want: the two hashes match, and 1 lock line. Undo: copy the `.bak-<date>` back over `ludusavi-wait-game.ps1`.

Then one real double launch, on either laptop, next time RimWorld is played (`ShreyasJenner` on the Surface, `guest` on the Omen): start `Desktop\RimWorld.lnk` twice, play, quit. `Get-Content "$HOME\ludusavi-wait-game.log" -Tail 4` should show one `another session of RimWorldWin64.exe is already running` line and one `backup "RimWorld" exit 0`. It can't be done through AcctBridge, which has no window. On 2026-12-13 the Surface's live saves differed from the newest backup in 2 files, probably because that backup is the Omen's from 2026-12-06, so a restore at launch is expected there.

**121. Smart App Control on the Omen** (read-only, as `alice`, not elevated):
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  "state: $((Get-MpComputerStatus).SmartAppControlState)"
  Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-CodeIntegrity/Operational'; Id = 3076, 3077 } -MaxEvents 200 -ErrorAction SilentlyContinue | Where-Object { $_.Message -match '\\Games\\' } | Select-Object -First 10 | ForEach-Object { "$($_.TimeCreated.ToString('s')) $($_.Id) $($_.Message)" }
} 2>&1 | Tee-Object "$HOME\paste-out\fu121-1-check.txt"
```
`3077` is a block, and `3076` is one that Evaluation would have made. `Off`: nothing to do. `On` or `Eval`: the user decides whether to turn it off, in Windows Security → App & browser control → Smart App Control settings. Turning it back on is reported to work since the April 2026 updates, but wasn't tried.

## 3. Maintenance

**74. The Omen's Tailscale in unattended mode.** As `guest`, which owns tailscaled now:
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  & 'C:\Program Files\Tailscale\tailscale.exe' set --unattended
  & 'C:\Program Files\Tailscale\tailscale.exe' debug prefs | Select-String ForceDaemon
} 2>&1 | Tee-Object "$HOME\paste-out\fu74-unattended.txt"
```
Pass: `"ForceDaemon": true`, and `ssh homelab true` works from both accounts with `guest` signed out (sign in only as `alice` after a restart). Don't expect `alice`'s `tailscale status` to work: on the Surface, unattended mode still answers a non-owner's CLI with `401 … server mode` (2026-11-26, `docs/services/tailscale.md`). Undo: `tailscale set --unattended=false`.

**75. The 4 TB disk's read speed.** Read-only. Run it when the disk is otherwise idle. It reads 1 GiB at five offsets and at S02E01's own first block, and prints the SMART attributes that show wear. `smartctl` needs `smartmontools`, and USB enclosures need `-d sat`.
```bash
mkdir -p ~/paste-out; {
DEV=$(findmnt -no SOURCE /mnt/hdd-4tb)
SZ=$(( $(sudo blockdev --getsize64 "$DEV") / 4194304 ))   # size in 4 MiB blocks
for pc in 1 25 50 75 95; do echo "$pc%: $(sudo dd if="$DEV" of=/dev/null bs=4M count=256 skip=$(( SZ * pc / 100 )) iflag=direct 2>&1 | tail -1)"; done
F=$(find /mnt/hdd-4tb/media/anime -path '*Ranma*' -name '*S02E01*' -type f | head -1)
B=$(sudo filefrag -v -b4194304 "$F" | awk '$1=="0:"{gsub(/\.\./," ");print $4}')   # first physical 4 MiB block
echo "file offset: $(sudo dd if="$DEV" of=/dev/null bs=4M count=256 skip="$B" iflag=direct 2>&1 | tail -1)"
sudo smartctl -a -d sat /dev/$(lsblk -no PKNAME "$DEV") | grep -iE 'Model|Reallocated|Pending|Uncorrect|CRC|Power_On|Load_Cycle'
} 2>&1 | tee ~/paste-out/fu75-disk-speed.txt
```
Pass: the outer offsets read at 75 MB/s or more, falling smoothly towards the inner ones, and the SMART counters (Reallocated, Pending, Uncorrectable) are 0. If the file's offset reads like its zone, it's geometry and nothing needs doing.

**76. Jellyfin hardware transcoding.** Check first (read-only):
```bash
mkdir -p ~/paste-out; {
sudo docker inspect jellyfin --format 'user={{.Config.User}}'
grep -E '^(UID|GID)=' ~/docker/jellyfin/.env
stat -c '%u:%g %n' ~/docker/jellyfin/config/data/subtitles ~/docker/jellyfin/config/log
getent group render video
sudo docker exec jellyfin /usr/lib/jellyfin-ffmpeg/vainfo --display drm --device /dev/dri/renderD128 2>&1 | head -3
} 2>&1 | tee ~/paste-out/fu76-1-check.txt
```
`vainfo` should fail now, since the device isn't in the container. Then the change, after `cp -p docker-compose.yml docker-compose.yml.bak-YYYYMMDD`: add `devices: ["/dev/dri/renderD128:/dev/dri/renderD128"]` and `group_add: ["<render GID>"]` to the service, then `sudo docker compose up -d`. Run `vainfo` again (it should list the iHD driver), then select Intel QuickSync (QSV) in Dashboard → Playback → Transcoding with the codecs `vainfo` lists. Test: play something with burned-in subtitles in the browser and check that the new `FFmpeg.Transcode-*` log has `-hwaccel qsv` (or `vaapi`). Undo: restore the compose backup, `up -d`, and set acceleration back to None.

**77. Re-link `bob-jellyfin`'s AniList account in Ani-Sync.** In the browser, as admin: Dashboard → Plugins → Ani-Sync. Pick the User, and set the provider dropdown to **AniList** (it starts on MyAnimeList). Press **Authorize** and open the link on a device with Tailscale connected. The link must start with `https://anilist.co/`. The person signs in with their own AniList account and approves the client. Ignore the "Success!" page, which shows even when linking fails, and press **Test Authentication**, which should show the AniList user name. Not around 02:30: the backup restart drops links not yet used. Afterwards, check that the User has an AniList token without printing it:
```bash
mkdir -p ~/paste-out; {
sudo cat ~/docker/jellyfin/config/plugins/configurations/jellyfin-ani-sync.xml | sed 's/></>\n</g' | grep -o -E '<(UserId|Name)>[^<]*<|<AccessToken>[^<]*<' | sed -E 's/<AccessToken>([^<]*)</AccessToken: \1/' | awk '/^AccessToken: /{print "AccessToken: <hidden, " length($0)-13 " chars>"; next} {print}'
sudo docker logs --since 1h jellyfin 2>&1 | grep -c 're-authenticate'
} 2>&1 | tee ~/paste-out/fu77-1-check.txt
```
Each `UserId` should be followed by an `AniList` name and a token of about 1,000 characters. The count of `re-authenticate` lines should be 0 after a sync. Then add the next re-link date, a year on less a month, as a new follow-up.

**83. Alert on failed subtitle extraction.** Manual check until the alert exists (read-only, last two days of logs):
```bash
mkdir -p ~/paste-out; {
L=$(ls -t ~/docker/jellyfin/config/log/log_*.log | head -2)
grep -h 'ffmpeg subtitle extraction failed' $L | grep -oE '/mnt/[^"\\]*\.(mkv|mp4|avi|m4v)' | sort -u | sed 's#^/mnt/hdd-4tb/media/##'
} 2>&1 | tee ~/paste-out/fu83-check.txt
```
Each file listed: run the runbook's Check block (`docs/runbooks/subtitles-appear-late.md`) and look for cause 5. For the alert, follow 79's route (`docs/services/jellyfin.md`, Ani-Sync failure alert): first check that `sudo docker logs jellyfin 2>&1 | grep -c 'ffmpeg subtitle extraction failed'` finds the line in the container log, not only in `config/log/`. If it does, add a second check for it to `/usr/local/sbin/anisync-alert.sh` (it isn't a `jellyfin_ani_sync` line, so it needs its own `awk` rule before `!/jellyfin_ani_sync/`), or make a copy with its own state file. Update the repo copy, `docs/runbooks/anisync-alert.sh`, too.

**86. Sunshine on the Omen.** Do follow-up 74 first if any away-from-home test is planned. Read-only hardware check, as `alice` on the Omen. Note that `ProductName` says "Windows 10" on Windows 11, so read `EditionID` and the build:
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
  "$($cv.EditionID) $($cv.DisplayVersion) build $($cv.CurrentBuild).$($cv.UBR)"
  Get-WinSystemLocale | Select-Object Name, LCID | Out-String
  Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, CurrentHorizontalResolution, CurrentVerticalResolution | Out-String
  Get-PnpDevice -Class Monitor -PresentOnly | Select-Object FriendlyName, Status | Out-String
  pnputil /enum-devices /class Display
  winget list --accept-source-agreements | Select-String -Pattern 'Sunshine|Apollo|Vibepollo|Parsec|RustDesk|Virtual.?Display'
} 2>&1 | Tee-Object "$HOME\paste-out\fu86-1-hardware.txt"
```
Then follow the Surface's steps on `docs/services/sunshine.md`:
- **Install:** the MSI, with the hash checked against GitHub's asset digest.
- **Tailnet-only:** the config keys and the firewall scope.
- **Display:** add the VDD only if the panel needs it.
- **Pairing:** add `192.0.2.11` as a second PC in VoidLink.

On a hybrid GPU, check in the log which encoder Sunshine picks. It captures only from the GPU driving the display.

Then check that ActivityWatch counts a streamed session (left over from follow-up 94, done 2026-12-15): stream a VN for a few minutes, then run the "Reading the totals" block on `docs/services/activitywatch.md` on the Omen. The VN's exe should show the streamed minutes as active.

**128. The last check: AntiMicroX after a restart** (the Surface, as `alice`). Use Start → Power → Restart, not Shut down or sleep, then sign in. AntiMicroX should be in the tray without being started by hand. Then, read-only and not elevated:
```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  "Booted:     $((Get-CimInstance Win32_OperatingSystem).LastBootUpTime)"
  Get-Process antimicrox -ErrorAction SilentlyContinue | ForEach-Object { "AntiMicroX: started $($_.StartTime), $($_.Path)" }
} 2>&1 | Tee-Object "$HOME\paste-out\fu128-9-restart.txt"
```
AntiMicroX's start time should be within a minute or two of the sign-in, after the boot time. Then mark 128 done in `FOLLOWUPS.md`, and in `docs/services/sunshine.md` § AntiMicroX replace "untested after a restart" with the date.

**88. Other Gitea clones on HTTPS.** This is read-only. Run it in each Windows account on the Omen, and again in each Surface account to catch repos other than `homeserver-repo`. It lists every Git clone under the profile, with its remote:
```powershell
& {
  Get-ChildItem $HOME -Directory -Recurse -Depth 6 -Filter .git -Force -ErrorAction SilentlyContinue |
    ForEach-Object { $r = $_.Parent.FullName; "$r  $(git -C $r remote get-url origin 2>$null)" }
  '---'; Test-Path "$HOME\.ssh\id_gitea"; Select-String -Path "$HOME\.ssh\config" -Pattern '^Host gitea$' -ErrorAction SilentlyContinue
} 2>&1 | Tee-Object "C:\Users\Public\Documents\fu88-1-$env:USERNAME.txt"
```
For each `https://gitea.example.com/…` remote:
1. Follow Step 1 of `C:\Users\Public\Documents\gitea-ssh-shreyasjenner.txt` on the Surface (key, alias, and host key `SHA256:hETaxYMDaj+6pies2qmI9XuT8KSlVAfAuFveAUTyj8I`).
2. Add the key in Gitea, under the account that this Windows account pushes as.
3. Switch the remote with `set-url`, as in `docs/runbooks/gitea-https-push-fails-authentication.md`.

Save the output to `C:\Users\Public\Documents`, not the profile, so the other account can read it.

**90. `addgame` and a known title with no save paths.** Repo work on the Omen as `alice`, then a recopy. No host change. A draft was written and tested on 2026-11-29, then set aside, and its diff is in `.scratch/followup90-setup-script.patch` (`git apply --check` it first). What it changes in `tools/ludusavi-setup-games.ps1`:
- `Get-Manifest` caches `manifest show --api`. That output is the merged manifest, primary plus `vn-manifest.yaml`, checked on 9-nine. `Get-InstallDirIndex` is built from it, and both caches are cleared after the script writes `vn-manifest.yaml`.
- `Test-WindowsSavePaths <title>` is true when the entry has a registry key, or a file path with no `when`, or a `when` with no `os` or with `os: windows`. A title the manifest doesn't have also counts as true, so it isn't asked about.
- After the title step: `elseif (-not (Test-WindowsSavePaths $tm.Title))` calls `Add-ManifestEntry $folder $dir $tm.Title`. Otherwise the game is skipped with the status `needs save paths`.
- `Add-ManifestEntry` takes `-Title`. It then prints "Ludusavi knows it as …", and writes the entry under that title. `Format-ManifestEntry` takes the folder as a separate `installDir`. The check after writing is `find <title>` plus `Test-WindowsSavePaths`.
- The first backup's undo line takes `backupPath` from `backups --api <title>` after the backup. Ludusavi reports it only once a backup exists, and it reads `…/9-nine-_Episode 1`. The old `Join-Path $BackupRoot $title` gave `9-nine-:Episode 1`, and LeyLine's `:` had the same problem.
- `-LudusaviConfig <dir>`, for tests only: it passes `--config <dir>` to every Ludusavi call, and the `config.yaml` check reads from that folder.

The test that passed: a scratch config folder holding a copy of `manifest.yaml` and `cache.yaml`, with an empty secondary `vn-manifest.yaml`, a `store: other` root and backup/restore paths in the scratch folder. The game was a fake `Games\9-nine-Episode 2\` with `savedata\data0.ksd` and an empty `nine_kokoiro2.exe`. Episode 2 has no save paths either. The runs were `-GamesRoot`, `-BackupRoot` and `-LudusaviConfig` on the scratch paths:
- A dry run reported `needs save paths`.
- An `-Apply` run with the answers `1` and `y` from stdin (`cmd /c "powershell … -File … < answers.txt"`) wrote the entry, found the 1 save, made the backup, created `Desktop\9-nine-Episode 2.lnk`, and printed the undo for `…\9-nine-_Episode 2`.
- A second dry run reported `already set up` without asking anything.

Then:
- Run a dry run over the real `C:\Games`: every game should be `already set up`, with no prompt.
- Delete the test shortcut, the transcripts and the empty `vn-manifest.yaml.bak-*` in `~`.
- Recopy the script to `C:\Tools\ludusavi\` and compare SHA-256 hashes, on the Omen and on the Surface.
- On `docs/services/syncthing.md`, update "Setting up games with the script" and the 9-nine bullet's "Why by hand".

**34. CGNAT check** (no change, a fact to record). On the server, `curl -s https://ifconfig.me; echo`; in the ISP's app, the WAN/Internet IP. Compare them by eye and don't paste either one. The same means a public IPv4 (no CGNAT); a `100.64.x.x`–`100.127.x.x` WAN address means CGNAT.

**11. More Kuma monitors** (tick "Kuma Alert" on each):
- `https://drive.example.com/status.php`
- `https://gitea.example.com/api/healthz`
- `https://journal.example.com/healthz`
- `https://ntfyhub.example.com/v1/health`
- `https://grafana.example.com/api/health`
- `https://dasha.example.com`
- `http://localhost:9917/healthcheck` (Euro-Office)

**122. Nextcloud 35.0.3 → 35.0.4.** Not near 02:30, with nothing uploading, and after a nightly backup that succeeded. It also comes with any full `stacks.sh update`. Follow `docs/runbooks/updating-containers.md`, with:
```bash
sudo ./stacks.sh update nextcloud
```
Then check:
```bash
mkdir -p ~/paste-out; {
sudo docker exec -u www-data nextcloud_app php occ status | grep -E 'versionstring|maintenance|needsDbUpgrade'
sudo docker exec nextcloud_app cat /etc/apache2/conf-enabled/zz-reqtimeout.conf
} 2>&1 | tee ~/paste-out/fu122-check.txt
```
Check: `versionstring: 35.0.4` or later, both flags `false`, and `body=0` in the Apache line. Then run check 2 of `docs/runbooks/nextcloud-browser-upload-stops.md` (`none within 25s`), and upload a small folder while opening another one: everything lands in the first. Undo: Nextcloud can't be downgraded, so going back means restoring the stack from the nightly backup.

**116. Alert when Nextcloud's background jobs stop.** Use the same pattern as the restic unit's healthchecks.io drop-in (`docs/services/restic.md`). In healthchecks.io, add a check "nextcloud cron" with period 5 min and grace 30 min; the grace covers the nightly backup, when runs are skipped. Put its ping URL in a root-only env file. Never echo it; it's a credential:
```bash
sudo install -m 600 /dev/null /etc/nextcloud-cron.env
sudo sh -c 'read -r -p "ping URL: " u; echo "HC_URL=$u" > /etc/nextcloud-cron.env'
sudo mkdir -p /etc/systemd/system/nextcloud-cron.service.d
sudo tee /etc/systemd/system/nextcloud-cron.service.d/healthchecks.conf >/dev/null <<'EOF'
[Service]
EnvironmentFile=-/etc/nextcloud-cron.env
ExecStartPost=/bin/sh -c '[ -n "$HC_URL" ] && /usr/bin/curl -fsS -m 10 --retry 3 -o /dev/null "$HC_URL" || true'
EOF
sudo systemctl daemon-reload
```
`ExecStartPost` on a oneshot runs only after `cron.php` exits 0, so a hung or failing run sends no ping, and the check goes down. A run skipped by `ExecCondition` doesn't ping either. Check: the check turns green within 5 minutes, and `sudo journalctl -u nextcloud-cron.service -n 5` shows no curl errors. Undo: remove the drop-in and the env file, then `daemon-reload`. Alternative without healthchecks.io: an Uptime Kuma push monitor, with the same drop-in pointing at Kuma's push URL. It goes through Kuma, which the backup also stops.

**115. The Announcements Crawler.** Read-only first: is there a newer `nextcloud_announcements` than 7.0.0, and is the hang reported upstream (github.com/nextcloud/nextcloud_announcements issues: search "Crawler", "cron", "CPU")?
```bash
O="sudo docker exec -u www-data nextcloud_app php occ"
$O app:list | grep -i announcement
$O app:update --showonly 2>&1 | grep -i announcement
```
If there's an update, update and enable the app, then run the control. Find the job id first:
```bash
$O app:update nextcloud_announcements; $O app:enable nextcloud_announcements
J=$($O background-job:list --class='OCA\NextcloudAnnouncements\Cron\Crawler' | grep -o -E '^\| *[0-9]+' | grep -o -E '[0-9]+' | head -n1); echo "job=$J"
time sudo docker exec -u www-data nextcloud_app timeout 180 php occ background-job:execute $J --force-execute; echo "rc=$? (124 = hangs)"
```
On `rc=124`, run `$O app:disable nextcloud_announcements` again. Also check `pgrep -af '^php -f /var/www/html/cron.php'`: if a timer run picked up the Crawler meanwhile, `sudo kill` it. Check: `rc=0` within seconds, and `lastcron` keeps moving for the next 15 minutes. Then resolve the incident. Undo: `app:disable`. If nothing is reported upstream, report it with the evidence from the incident (version 7.0.0 on Nextcloud 35.0.3; pure user-space loop; no outside connections; reproducible with `--force-execute`).

**114. MariaDB 10.6 → 10.11 for Nextcloud.** On its own day, not near 02:30. Read-only pre-check:
```bash
cd ~/docker/nextcloud
grep -n -E 'image:|MARIADB_AUTO_UPGRADE|command:' docker-compose.yml
sudo docker exec nextcloud_db mariadb --version
sudo restic snapshots --latest 1 --tag docker 2>/dev/null | tail -n 3    # last night's backup exists (see the Restic page for the env it needs)
df -h ~/docker | tail -n 1
```
Then, in one change block:
1. Turn on maintenance mode: `occ maintenance:mode --on`.
2. Dump inside the container, so the password stays in its environment: `sudo docker exec nextcloud_db sh -c 'mariadb-dump -u root -p"${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}" --single-transaction --routines nextcloud' > ~/nextcloud-db-YYYYMMDD.sql`, then `ls -la` it and check its last line is `-- Dump completed`.
3. Back up the compose file: `cp -p docker-compose.yml docker-compose.yml.bak-YYYYMMDD`.
4. Set `image: mariadb:10.11`, and add `MARIADB_AUTO_UPGRADE: "1"` to `db`'s environment (or run `mariadb-upgrade` by hand after the start).
5. `sudo docker compose up -d db`, then `sudo docker logs nextcloud_db --tail 30`, which should show the upgrade finishing.
6. Turn maintenance mode off.

Check: `mariadb --version` shows 10.11, `occ status` is clean, `curl -s localhost:8080/status.php` works, a document opens in Euro-Office, and `lastcron` keeps moving. Undo: stop `db`, put the compose backup back, move `./db` aside, start 10.6 on an empty `./db`, and load the dump. Find out where `./db` is before starting (a page gap).

**1. Reserve the LAN address:** blocked, no admin access to the router (2026-10-30), and no longer needed since 37 (2026-11-18).

**36. MagicDNS SERVFAIL on the server.** Read-only:
```bash
for n in manga.example.com example.com homelab.tail0000.ts.net; do echo "$n: $(dig @100.100.100.100 $n +tries=1 +time=3 | grep -o 'status: [A-Z]*')"; done
tailscale dns status 2>/dev/null | head -30
```
If every public name fails, the tailnet has no global nameserver or MagicDNS forwarding is broken: check DNS in the Tailscale admin console. If only `example.com` fails, look for a split-DNS entry for that domain.

**Low priority or optional:**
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
Run it from `navidrome-tag-audit.service` (`Type=oneshot`) and `navidrome-tag-audit.timer` (`OnCalendar=weekly`, `Persistent=true`), then `sudo systemctl daemon-reload && sudo systemctl enable --now navidrome-tag-audit.timer`. For the token, do what 43 did (`docs/services/lrcget.md`, Failure alert): a token of its own, written into a root-only `EnvironmentFile=` with `ntfy token add … 2>&1 | grep -o 'tk_…' | sudo tee -a` so it's never printed, with the topic copied from `/etc/wifi-rate-check.env`, sent to `http://localhost:10230/`. Then the script needn't hold the token or be `chmod 700`. An edition kept separate on purpose would alert every week, so add a `and album not in (...)` exclusion if one turns up. Check: `sudo systemctl start navidrome-tag-audit.service` sends a push while follow-up 44 is still open, and nothing after. Undo: `sudo systemctl disable --now navidrome-tag-audit.timer` and delete the three files.

**51. Web-player lyrics from `.lrc`.** Nothing to run until upstream ships it. After a Navidrome update, check the version, then read that release's notes on [GitHub releases](https://github.com/navidrome/navidrome/releases) for "lyrics" (and whether PR #5733 is merged):
```bash
mkdir -p ~/paste-out; { sudo docker exec navidrome /app/navidrome --version; } 2>&1 | tee ~/paste-out/nd-lyrics-51.txt
```
Then play Lupe Fiasco, *NAOMI* in Firefox (it has only a `.lrc`, and its `media_file.lyrics` is `[]`) and open the lyrics. If they show, mark 51 done and set the incident to resolved. No change, so no undo.

**131. Block output into `paste-out`.** The Surface is done (both accounts, and the scripts recopied), and so is homelab (`docs/hosts/homelab.md` § Block output). The Omen gets the scripts with 95's copy.

1. **List, in each of the Omen's accounts** (`alice` and `guest`; not elevated, read-only apart from making the folder). It prints names, never contents:
   ```powershell
   $null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
     "== $(whoami) on $env:COMPUTERNAME"
     $move = @(Get-ChildItem -LiteralPath $HOME -File -Filter *.txt | Where-Object { $_.Extension -eq '.txt' -and $_.Name -notlike '*.bak*' })
     "== to move: $($move.Count)"
     $move | Sort-Object Name | ForEach-Object { '{0,9}  {1:yyyy-MM-dd}  {2}' -f $_.Length, $_.LastWriteTime, $_.Name }
     '== staying (other loose files; the registry hive left out)'
     Get-ChildItem -LiteralPath $HOME -File -Force | Where-Object { $move.FullName -notcontains $_.FullName -and $_.Name -notlike 'ntuser*' } | ForEach-Object { $_.Name }
   } 2>&1 | Tee-Object "$HOME\paste-out\fu131-2-list.txt"
   ```
   And on `laptop-1` (type `bash` first: the block passes `bash -n` and `dash -n`, but `zsh -n` wasn't run):
   ```bash
   mkdir -p ~/paste-out; {
   echo "== $(whoami) on $(hostname)"
   find ~ -maxdepth 1 -type f -name '*.txt' ! -name '*.bak*' | sort | sed 's#.*/#move  #'
   echo '== staying: other loose files'
   find ~ -maxdepth 1 -type f ! -name '.*' \( ! -name '*.txt' -o -name '*.bak*' \) | sort | sed 's#.*/##'
   } 2>&1 | tee ~/paste-out/fu131-2-list.txt
   ```
   Read the list before the move. Anything in "to move" (or `move`) that a page or a follow-up still needs in `~`: leave this account for now, and add a `! -name` (Linux) or a `-notlike` (Windows) for it. A folder of older output made by hand, like homelab's `~/scripts-outputs/`, goes into `paste-out` too (the user wants one folder): list it, then move it as `docs/hosts/homelab.md` § Block output records.

2. **Move** (same accounts and hosts). A file already in `paste-out` under the same name is skipped and named. Windows:
   ```powershell
   $null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
     $d = "$HOME\paste-out"; $m = "$d\moved-from-home.txt"; $n = 0
     foreach ($f in @(Get-ChildItem -LiteralPath $HOME -File -Filter *.txt | Where-Object { $_.Extension -eq '.txt' -and $_.Name -notlike '*.bak*' })) {
       if (Test-Path -LiteralPath "$d\$($f.Name)") { "skipped, already in paste-out: $($f.Name)"; continue }
       Move-Item -LiteralPath $f.FullName -Destination $d
       Add-Content -LiteralPath $m -Value $f.Name; $n++
     }
     "moved: $n; loose *.txt left in ${HOME}: $(@(Get-ChildItem -LiteralPath $HOME -File -Filter *.txt | Where-Object { $_.Extension -eq '.txt' }).Count)"
   } 2>&1 | Tee-Object "$HOME\paste-out\fu131-3-move.txt"
   ```
   Undo: `Get-Content "$HOME\paste-out\moved-from-home.txt" | ForEach-Object { Move-Item -LiteralPath "$HOME\paste-out\$_" -Destination $HOME }`

   Linux:
   ```bash
   mkdir -p ~/paste-out; {
   M="$HOME/paste-out/moved-from-home.txt"; C="$HOME/paste-out/.fu131-candidates"; n=0
   find ~ -maxdepth 1 -type f -name '*.txt' ! -name '*.bak*' | sort > "$C"
   while IFS= read -r f; do
     b=${f##*/}
     if [ -e "$HOME/paste-out/$b" ]; then echo "skipped, already in paste-out: $b"; continue; fi
     mv -n -- "$f" "$HOME/paste-out/" && echo "$b" >> "$M" && n=$((n + 1))
   done < "$C"
   rm -f "$C"
   echo "moved: $n; loose *.txt left: $(find ~ -maxdepth 1 -type f -name '*.txt' | wc -l)"
   } 2>&1 | tee ~/paste-out/fu131-3-move.txt
   ```
   Undo: `while IFS= read -r b; do mv -n -- "$HOME/paste-out/$b" ~/; done < ~/paste-out/moved-from-home.txt`

   Want: "loose left" counts only the `*.bak*` text files (such as `ShreyasJenner`'s `user-path.bak-*.txt`). Record each machine on its host page, as `docs/hosts/surface.md` § alice's home folder does, then mark 131 done.

## 4. Side projects

**126. `homelab-audit` and `homelab-publish`.** This is repo work, not paste blocks. Write it test-first with the `tdd` skill, and write the skill text with the `writing-for-agents` skill. Run it where `python3` and `pytest` exist: on 2026-12-15 the Surface's Windows had no `python3` on PATH.
1. **Baseline.** Run `python3 -m pytest -q .claude/skills/homelab-mirror/ .claude/skills/homelab-mirror-audit/`, then `/homelab-mirror` up to its build. Note the Mirror's `main` hash and that its leak check is clean.
2. **Rename.** `git mv .claude/skills/homelab-mirror-audit .claude/skills/homelab-audit`. Update `homelab-mirror/SKILL.md`, `SKILLS.md`, the skill's own `SKILL.md`, and the two comment headers in `homelab-mirror/cuts.txt` (lines 215 and 354 on 2026-12-15). Then `grep -rn 'mirror-audit' --exclude-dir=.git .` should show only history.
3. **Targets in `audit.py`.** Add a `--target <name>` option, defaulting to `mirror`. A project target comes from `homelab-audit/projects.txt`, with one line per project: name, clone path, GitHub remote URL, test command, last published commit. For a project:
   - `check` runs only `homelab-mirror/leak_check.py` on the clone (the map, `forbidden.txt`, and `identity.txt`'s email), with no rebuild or compare;
   - `meta`, `prepare`, `where`, `diff` and `mark` read the clone instead of the Mirror checkout.
   State moves per target: `.scratch/mirror-audit/` becomes `.scratch/audit/mirror/`, and the ref becomes `refs/audited/<target>`. The Mirror's `refs/audited/main` is renamed `refs/audited/mirror` the first time the new version runs, so its diff reviews carry on from where they were.
4. **`READING.md`.** Add a "Side projects" section: there are no stand-ins, so any real value the Hidden list covers is blocking, and `audit.py map --at` doesn't apply.
5. **Tests first.** New `test_audit.py` cases build a throwaway project repo in `tmp_path` with one planted problem each: a tailnet IP, a hostname from the map, a forbidden term, the wrong author email, and the wrong `github` remote. Each must block. A clean project must pass. The existing tests must pass without changes.
6. **`homelab-publish`.** Create `.claude/skills/homelab-publish/SKILL.md` with `disable-model-invocation: true`. Its steps:
   1. Check that the project is in `projects.txt` and that its `github` remote matches.
   2. Run the project's test command.
   3. Run `/homelab-audit --target <project>`: a full audit when the project has no published commit yet, otherwise a diff review.
   4. Print the `git push` command. The user pushes.
   5. Record the published commit and date in `projects.txt` and on the project's Playbook page.
   Add rows for `homelab-audit` (renamed) and `homelab-publish` to `SKILLS.md`.

Done when:
- `python3 -m pytest -q .claude/skills/homelab-mirror/ .claude/skills/homelab-audit/` passes;
- `/homelab-mirror` builds with `Leak check: clean.`;
- the Mirror's earlier commits have the same hashes as in step 1 (the rebuild only appends);
- `grep -rn 'mirror-audit' --exclude-dir=.git .` finds nothing outside history.

**129. Let the Actions runner's jobs reach only Gitea through Caddy** (homelab). Page: `docs/services/gitea-runner.md` § Security. Not while a telegraph run is going (`gt run list -R ShreyasJenner/telegraph`).

1. **Read** the site block's opening line and the `handle`s, to check where the new block goes:
   ```bash
   mkdir -p ~/paste-out; { cd ~/docker/caddy && grep -nE '^[^[:space:]#].*\{|handle|abort' Caddyfile; } 2>&1 | tee ~/paste-out/fu129-1.txt
   ```
2. **Change** (Caddyfile backup, validate before reload). Named matchers in `handle` keep their order of appearance, so a `handle` placed first wins over the per-service ones. Adjust the `awk` pattern if step 1 shows a different site address than `*.example.com {`:
   ```bash
   mkdir -p ~/paste-out; {
   cd ~/docker/caddy && cp -p Caddyfile Caddyfile.bak-YYYYMMDD-129
   awk '{print} /^\*\.example\.com \{/ && !done {print "\t@runner_jobs {\n\t\tremote_ip 172.16.0.0/24\n\t\tnot host gitea.example.com\n\t}\n\thandle @runner_jobs {\n\t\tabort\n\t}\n"; done=1}' Caddyfile.bak-YYYYMMDD-129 > Caddyfile
   diff Caddyfile.bak-YYYYMMDD-129 Caddyfile
   sudo docker exec caddy caddy validate --config /etc/caddy/Caddyfile && sudo docker exec caddy caddy reload --config /etc/caddy/Caddyfile && echo RELOADED
   } 2>&1 | tee ~/paste-out/fu129-2.txt
   ```
   Undo: `cd ~/docker/caddy && cp -p Caddyfile.bak-YYYYMMDD-129 Caddyfile && sudo docker exec caddy caddy reload --config /etc/caddy/Caddyfile`
3. **Check** from the runner's network: Gitea answers, another host is cut off (`wget` reports an error or an empty reply), and the tailnet still gets both:
   ```bash
   mkdir -p ~/paste-out; {
   for u in https://gitea.example.com/api/healthz https://journal.example.com/; do echo "--- $u"
     sudo docker run --rm --network gitea-runner_default --entrypoint sh gitea/runner:6.2.0-dind -c "wget -qO /tmp/o -T 10 $u; echo exit \$?; head -c 120 /tmp/o; echo"
   done
   curl -sS -o /dev/null -w 'host journal: %{http_code}\n' https://journal.example.com/
   } 2>&1 | tee ~/paste-out/fu129-3.txt
   ```
   Then rerun the latest telegraph run (`gt run rerun <n> -R ShreyasJenner/telegraph` on `laptop-2`), and expect `test` to pass.

**132. Show a session its telegraph name without asking Claude.** The server and the `v0.3.0` script are done in `desktop-pc` (`guest`). The `laptop-3` blocks were sent to `laptop-3-6sff` by telegraph mail (message 48). Left: `laptop-3` (both accounts), `laptop-1` and `laptop-2` (out of reach on 2026-12-17), then step 6 in each. Page: `docs/services/telegraph.md`.

1–4. **Done (2026-12-17).** The server runs telegraph `v0.2.0` (`a6dbf73`) since 23:24 UTC, and the old image is kept as `telegraph-telegraph:v0.1.0`. `v0.3.0` (`111e996`) changes only the hook script, so the server stays on `v0.2.0`.
   - **`v0.2.0`:** the `systemMessage` `telegraph: <name>`, `names.log`, and `<name> - <title>` for a title the user set.
   - **`v0.3.0`:** a session with no title of the user's gets `<name>` as its title, since the VS Code extension doesn't draw the `systemMessage` (user's choice, 2026-12-17).
   - **Script SHA-256 at `v0.3.0`:** `ded8ff6dca9ebc67317b63a84ddd9d30af88a30556cbcb373175b25c970bf29a`.
5. **Recopy the `v0.3.0` script.** Done in `desktop-pc` (`guest`). The three Windows accounts already got `v0.2.0` that day, with backups `.bak-20261217`, so these blocks back up to `.bak-YYYYMMDD-pre-v0.3.0`. Each block refuses to copy if the script is already `v0.3.0`, the clone fails, the script has CR bytes, its hash differs from the tag's blob or from the SHA-256 above, or the backup already exists. The PowerShell blocks parse in 5.1.
   - `laptop-3` (`ShreyasJenner`), PowerShell 5.1, not elevated (or through AcctBridge, as for `v0.2.0`):
     ```powershell
     $null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
     $tag = 'v0.3.0'
     $want = 'DED8FF6DCA9EBC67317B63A84DDD9D30AF88A30556CBCB373175B25C970BF29A'
     $dst = "$HOME\.claude\telegraph-hook.sh"
     $bak = "$dst.bak-" + (Get-Date -Format yyyyMMdd) + '-pre-v0.3.0'
     $tmp = Join-Path $env:TEMP "fu132-telegraph"
     'before: ' + (Get-FileHash $dst).Hash.Substring(0, 12)
     if ((Get-FileHash $dst).Hash -eq $want) { 'already v0.3.0, nothing changed'; return }
     if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
     git -c core.autocrlf=false -c advice.detachedHead=false clone --quiet --depth 1 --branch $tag git@gitea:ShreyasJenner/telegraph.git $tmp
     if ($LASTEXITCODE -ne 0) { 'clone failed, nothing changed'; return }
     $src = Join-Path $tmp 'client\telegraph-hook.sh'
     $blob = git -C $tmp rev-parse "${tag}:client/telegraph-hook.sh"
     $file = git -C $tmp hash-object 'client/telegraph-hook.sh'
     if ([IO.File]::ReadAllBytes($src) -contains 13) { "CR bytes in $src, nothing changed"; return }
     if ($blob -ne $file) { "hash mismatch ($file vs $blob), nothing changed"; return }
     if ((Get-FileHash $src).Hash -ne $want) { "the clone's script isn't the expected v0.3.0 file, nothing changed"; return }
     if (Test-Path $bak) { "$bak exists, nothing changed"; return }
     Copy-Item $dst $bak
     Copy-Item $src $dst
     'old: ' + (Get-FileHash $bak).Hash.Substring(0, 12)
     'new: ' + (Get-FileHash $dst).Hash.Substring(0, 12) + '  matches v0.3.0: ' + ((Get-FileHash $dst).Hash -eq $want)
     Remove-Item -Recurse -Force $tmp
     } 2>&1 | Tee-Object "$HOME\paste-out\fu132-7.txt"
     ```
     Undo: `Copy-Item "$HOME\.claude\telegraph-hook.sh.bak-YYYYMMDD-pre-v0.3.0" "$HOME\.claude\telegraph-hook.sh"`
   - `laptop-3` (`alice`), PowerShell 5.1, **elevated**, after `ShreyasJenner`'s copy shows `True`. `alice`'s Gitea key can't read the repo, so this copies `ShreyasJenner`'s new copy once it hashes to `v0.3.0`:
     ```powershell
     $null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
     $want = 'DED8FF6DCA9EBC67317B63A84DDD9D30AF88A30556CBCB373175B25C970BF29A'
     $src = 'C:\Users\ShreyasJenner\.claude\telegraph-hook.sh'
     $dst = 'C:\Users\alice\.claude\telegraph-hook.sh'
     $bak = "$dst.bak-" + (Get-Date -Format yyyyMMdd) + '-pre-v0.3.0'
     'before: ' + (Get-FileHash $dst).Hash.Substring(0, 12)
     if ((Get-FileHash $dst).Hash -eq $want) { 'already v0.3.0, nothing changed'; return }
     if ((Get-FileHash $src).Hash -ne $want) { "ShreyasJenner's copy isn't v0.3.0, nothing changed"; return }
     if (Test-Path $bak) { "$bak exists, nothing changed"; return }
     Copy-Item $dst $bak
     Copy-Item $src $dst
     'old: ' + (Get-FileHash $bak).Hash.Substring(0, 12)
     'new: ' + (Get-FileHash $dst).Hash.Substring(0, 12) + '  matches v0.3.0: ' + ((Get-FileHash $dst).Hash -eq $want)
     } 2>&1 | Tee-Object "$HOME\paste-out\fu132-7-alice.txt"
     ```
     Undo (elevated): `Copy-Item 'C:\Users\alice\.claude\telegraph-hook.sh.bak-YYYYMMDD-pre-v0.3.0' 'C:\Users\alice\.claude\telegraph-hook.sh'`
   - `laptop-1` (`alice`) and `laptop-2` (`alice`). These are still on `v0.1.0`, and go straight to `v0.3.0`. On 2026-12-17 the block passed `bash -n`, `dash -n` and `zsh -n` (zsh 5.9 unpacked in WSL on the Omen). It also ran under all three shells with a fake `HOME` and a local repo holding the `v0.3.0` script: it copied, then said "already v0.3.0", then stopped at an existing backup. It writes `${tag}:client/…`: zsh would expand an unbraced `$tag:client/…` to `v0.3.0lient/…` (see `AGENTS.md`).
     ```bash
     mkdir -p ~/paste-out; {
     tag=v0.3.0; want=ded8ff6dca9ebc67317b63a84ddd9d30af88a30556cbcb373175b25c970bf29a
     dst=$HOME/.claude/telegraph-hook.sh; bak=$dst.bak-$(date +%Y%m%d)-pre-v0.3.0; tmp=$(mktemp -d)
     echo "before: $(sha256sum "$dst" | cut -c1-12)"
     if [ "$(sha256sum "$dst" | cut -d' ' -f1)" = "$want" ]; then
       echo "already v0.3.0, nothing changed"
     elif ! git -c core.autocrlf=false -c advice.detachedHead=false clone --quiet --depth 1 --branch "$tag" git@gitea:ShreyasJenner/telegraph.git "$tmp/t"; then
       echo "clone failed, nothing changed"
     elif grep -q "$(printf '\r')" "$tmp/t/client/telegraph-hook.sh"; then
       echo "CR bytes in the clone's script, nothing changed"
     elif [ "$(git -C "$tmp/t" hash-object client/telegraph-hook.sh)" != "$(git -C "$tmp/t" rev-parse "${tag}:client/telegraph-hook.sh")" ]; then
       echo "hash mismatch with the tag's blob, nothing changed"
     elif [ "$(sha256sum "$tmp/t/client/telegraph-hook.sh" | cut -d' ' -f1)" != "$want" ]; then
       echo "the clone's script isn't the expected v0.3.0 file, nothing changed"
     elif [ -e "$bak" ]; then
       echo "$bak exists, nothing changed"
     else
       cp -p "$dst" "$bak" && cp "$tmp/t/client/telegraph-hook.sh" "$dst" && ls -l "$dst" "$bak"
       echo "old: $(sha256sum "$bak" | cut -c1-12)"
       echo "new: $(sha256sum "$dst" | cut -c1-12)  matches v0.3.0: $([ "$(sha256sum "$dst" | cut -d' ' -f1)" = "$want" ] && echo yes || echo no)"
     fi
     rm -rf "$tmp"
     } 2>&1 | tee ~/paste-out/fu132-7.txt
     ```
     Undo: `cp -p ~/.claude/telegraph-hook.sh.bak-YYYYMMDD-pre-v0.3.0 ~/.claude/telegraph-hook.sh`

     The clone URL `git@gitea:ShreyasJenner/telegraph.git` assumes the account's key can read the repo. If the clone fails, copy the script the way that machine got `v0.1.0` (Clients table on the page), and check its SHA-256 against `ded8ff6d…`.
6. **Check** in each account: open a new Claude Code tab and send a short prompt. The tab's title should become `<name>` and stay that way. Then `/rename fu132 check`, send another prompt, and look for `<name> - fu132 check`. Then read the log:
   - Windows: `Get-Content "$HOME\.claude\telegraph\names.log" -Tail 3`
   - Linux: `tail -n 3 ~/.claude/telegraph/names.log`

   **Done in `desktop-pc` (`guest`), 2026-12-17:** `desktop-pc-r6p2` became the tab's title and kept it, `/rename` gave `desktop-pc-r6p2 - fu132 check`, and `names.log` named it with the right folder. With `v0.2.0`, `alice`'s account wrote `names.log`, and the title prefix worked there. The VS Code extension draws no `systemMessage`.

Done when:
- in every account, a new session's title is its name after its first prompt, and `names.log`'s last line names it with the right folder;
- a renamed session's title gets the name in front, and the prompt still goes through;
- the session still knows its own name (`list_sessions` works from it), and mail from another machine still arrives through the prompt hook;
- the Clients table in `docs/services/telegraph.md` records `v0.3.0` and the checks in every account. Telegraph's open checks are all settled in its `docs/design.md` (2026-12-17).

**133. Telegraph: sessions find overlapping work on their own.** This is design work, then repo work, in a session opened in `~/dev/projects/gitea/telegraph` under `ShreyasJenner`'s account (`laptop-2`, or another machine where that account has the clone). The Surface's `alice` key can't read the repo. No paste blocks yet. The outline, obstacles and phases are in FOLLOWUPS.md's entry 133. Page: `docs/services/telegraph.md`.
1. **Read the telegraph repo first:** `AGENTS.md`, `GLOSSARY.md`, `docs/design.md`, `docs/v1-plan.md`, `client/telegraph-hook.sh` and `client/README.md`, and the server's `/v1/hooks/*` handlers and its store. Check the outline against them: what the hook already sends and how it parses JSON, how sessions and "online" are stored, how the mail frame is worded, and whether 132 has changed the `SessionStart` hook yet. Fill in details, and drop or narrow whatever the code makes unnecessary or harder than the outline assumes.
2. **Settle the design with the user** (the `grilling` skill). At least: which phases to build; how a repo and a path are named across Windows and Linux; how the client gets `file_path` without sending file contents; when a lease is released and when it expires; what a session does when another one holds a claim.
3. **Check the two unverified points** before relying on them: `PostToolUse` `additionalContext` in the VS Code extension, and whether a `Monitor` event wakes an idle session.
4. **Write it down** in `docs/design.md` and a plan in the style of `docs/v1-plan.md`, then build test-first with that repo's `tdd` skill, one phase per tag. Deploying and recopying the hook follow 132's steps 4–6.

Done when the chosen phases are released, deployed and checked across two machines: an edit to a file another session has touched produces a warning in that session, and no edit produces one otherwise.
