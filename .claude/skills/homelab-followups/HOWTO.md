# Open follow-ups: drafted commands

Drafted 2026-10-28 and untested; the numbers are those in [`FOLLOWUPS.md`](FOLLOWUPS.md). The sections are in priority order, and a section is deleted once its follow-up is done. The user decided against clean-up for 27 and 31, so those are optional.

## 1. Security

**4. Bind published ports to `127.0.0.1`, one stack at a time.** The monitoring stack is done (follow-up 10, 2026-11-03); the same `sed` worked there: `sed -i -E 's/- "\$\{([A-Z]+_HOST_PORT)\}:/- "127.0.0.1:${\1}:/' docker-compose.yml`, after a `cp -p` backup and followed by a `diff`. Stacks that write their port lines differently need their own edit. Nextcloud `8080` and Euro-Office `9917` can be included since 37 (2026-11-18): they call each other on the `office` network, and Funnel and Caddy use `localhost`. Ports: Nextcloud 8080, Euro-Office 9917, ntfy 10230, Gitea 8310/8312, Memos 9418, Mindwtr 6301/6302, Actual Budget 5006, Navidrome 4533, Kavita 5000, Jellyfin 8167 (TCP only). Before starting, find callers that use the LAN IP (`-o` prints only the match, so no secrets):
```bash
sudo grep -rno '198\.51\.100\.10:[0-9]*' ~/docker --include='*.yml' --include='*.yaml' --include='.env' --include='*.ini' --include='*.json' --include='*.xml' 2>/dev/null | sort -u
```
Check each stack: its Caddy URL loads and its Kuma monitor stays green. When everything is done, the LAN-exposure incident can be resolved.

**112. Grants to groups and owners in the other laptop profiles.** Follow-up 111 found two kinds of opening in guest's profile on the Omen that an SID count misses: an entry of its own for `BUILTIN\Users` (Desktop had Modify), and objects owned by the other account, whose owner can rewrite their ACLs (incident `docs/incidents/2026-12-10-guest-desktop-open-to-alice.md`). Follow-up 55 checked only `guest`'s SID in `alice`'s profile. Scan three profiles: `alice`'s on the Omen (other account `guest`), and on the Surface both `alice`'s (other `ShreyasJenner`) and `ShreyasJenner`'s (other `alice`). Run the scan in each account on its own profile, unelevated, with `$other` set. It's read-only and prints only paths and entries. Save it as a `.ps1` file and run it with `& '<path>'`: pasting can break a long block (runbook `docs/runbooks/paste-block-ran-nothing.md`).
```powershell
& {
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
} 2>&1 | Tee-Object "$HOME\fu112-1-scan.txt"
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

**71. A bigger backup disk** (4 TB), once the script's 85% warning fires. Read-only first: `df -h /mnt/backup-hdd | tail -1`, then `lsblk -o NAME,SIZE,MODEL,LABEL,MOUNTPOINT` to find the new disk. Plug it in, `sudo mkfs.ext4 -L backup4tb /dev/sdX1` (check the device twice: `sdX` changes between boots), and mount it at a temporary path. With the timer stopped (`sudo systemctl stop restic-docker-backup.timer`), run `sudo systemd-run --unit=repo-move -p RequiresMountsFor=/mnt/backup-hdd rsync -aH /mnt/backup-hdd/restic-repo/ <tmp>/restic-repo/`. Then `touch <tmp>/.backup-drive`, put the new UUID in the `/mnt/backup-hdd` line of fstab (after a `cp -p` backup), remount, run `$R check`, and start the timer again. Undo: the old disk and the fstab `.bak` are unchanged. Keep the old disk untouched until a nightly run on the new one has passed.

**93. Back up ActivityWatch's history** (Surface, as alice, not elevated; plus homelab for the Syncthing folder). The plan and its reasons are in `docs/research/activitywatch-play-time-backup.md` ("The recommended method"), which has untested sketches of the filter, the totals script and the read block. The steps, each its own paste block:
1. **Read-only pre-check:** read Tsukihime's real Firefox window title, using the totals block on `docs/services/activitywatch.md` with Tsukihime open. Check whether `Register-ScheduledTask` for alice works without elevation (`Get-ScheduledTask` only).
2. **Local undo:** save one `/api/0/export` to `$HOME\aw-export-laptop-3-YYYYMMDD.json` with `Invoke-WebRequest -OutFile`, not in a synced folder. Print only its size.
3. **Config:** `cp`-style backups of `aw-watcher-window.toml` and `aw-watcher-afk.toml` (`.bak-YYYYMMDD`). Append the two `privacy_filter` rules, and set `timeout = 600` under `[aw-watcher-afk]`, not the testing section. Quit ActivityWatch from the tray and start it again. Check: after a minute, the window bucket's newest events have the title `excluded` (print only the title, and only whether it equals `excluded` or `Tsukihime`). The aw-watcher-window log shows no "rule skipped" error, since a bad regex skips its rule silently and titles would leak.
4. **Syncthing folder:** create `/mnt/hdd-4tb/media/games/saves/playtime` as `alice`. Add the folder `playtime` on homelab (`syncthing cli`, path `/saves-playtime` or a second mount, depending on how `/saves` is mounted; check the compose file first), with staggered versioning as for `ludusavi`, shared with `surface`. Accept it on the Surface at `C:\Users\alice\playtime`. restic's `media/games/saves` path already covers it. Check `restic ls latest | grep playtime` after the next nightly run.
5. **Script and task:** copy the totals script to `C:\Tools\activitywatch\Write-PlayTotals.ps1`. Run it once by hand with `-Since 2026-11-30`, then compare `totals-laptop-3.csv`'s `SR_En.exe` rows against the lifetime block. Register the task: at logon with a 10-minute delay, daily at 12:00, `StartWhenAvailable`, run only when alice is signed in.

Check: the task's `LastTaskResult` is 0; the CSV is on homelab (`ls -l` on the folder); the next restic snapshot lists it. Undo:
- `Unregister-ScheduledTask -TaskName 'ActivityWatch totals' -Confirm:$false`;
- restore the two `.toml` backups and restart ActivityWatch;
- remove the `playtime` folder from Syncthing on both sides.

**94. ActivityWatch on the Omen** (as `alice`, not elevated). After 93, repeat its steps on the Omen:
1. `winget install --id ActivityWatch.ActivityWatch -e --interactive`, then read the bucket names (`/api/0/buckets/`) for the host suffix.
2. Copy the Surface's two `.toml` changes.
3. In SyncTrayzor, accept `playtime` at `C:\Users\alice\playtime`, once homelab shares it with `omen`.
4. Copy `Write-PlayTotals.ps1` to `C:\Tools\activitywatch\` and register the same task.

Check: `totals-<suffix>.csv` appears on homelab and on the Surface, and the read block in the research note adds both files. Once Sunshine is on the Omen (86), stream a VN for a few minutes and check that it counts. Undo: as in 93, plus `winget uninstall --id ActivityWatch.ActivityWatch -e`.

**95. Wait-script shortcuts for second-account games** (Surface, as `ShreyasJenner`, not elevated). Read-only first: list that account's shortcuts that start Fields of Mistria, and Ludusavi's view of its saves:
```powershell
& {
  $sh = New-Object -ComObject WScript.Shell
  Get-ChildItem "$HOME\Desktop", "$env:APPDATA\Microsoft\Windows\Start Menu", "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar" -Recurse -Filter *.lnk -ErrorAction SilentlyContinue |
    ForEach-Object { $l = $sh.CreateShortcut($_.FullName); if ("$($l.TargetPath) $($l.Arguments)" -match 'Mistria') { '{0} -> {1} {2}' -f $_.FullName, $l.TargetPath, $l.Arguments } }
  & C:\Tools\ludusavi\ludusavi.exe backup --preview --api "Fields of Mistria" | Select-String '"change"' | Group-Object { $_.Line.Trim() } | ForEach-Object { '{0}  x{1}' -f $_.Name, $_.Count }
} 2>&1 | Tee-Object "$HOME\fu94-1-check.txt"
```
If the saves aren't `Same`, run `ludusavi backup --force "Fields of Mistria"` first. Then make the shortcut as for RimWorld, after `Copy-Item` of the old `.lnk` to `~\<name>.lnk.bak-<date>`:
```powershell
& {
  $lnk = "$HOME\Desktop\Fields of Mistria.lnk"
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
  $s.TargetPath = 'C:\Tools\ludusavi\ludusavi.exe'
  $s.WorkingDirectory = 'C:\Games\Fields of Mistria'
  $s.Arguments = 'wrap --name "Fields of Mistria" --force --ask-downgrade --no-backup --gui -- "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Tools\ludusavi\ludusavi-wait-game.ps1" "C:\Games\Fields of Mistria\FieldsOfMistria.exe" -Title "Fields of Mistria"'
  $s.Save()
  $c = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk); "$($c.TargetPath) $($c.Arguments)"
} 2>&1 | Tee-Object "$HOME\fu94-2-shortcut.txt"
```
Test: play, quit, then check that `~\ludusavi-wait-game.log` has `backup "Fields of Mistria" exit 0` and the preview is all `Same`. Undo: copy the `.bak` back, or delete the new `.lnk` if there was none. For the tools, change `$wrapRx` in `sunshine-sync-apps.ps1` and `ludusavi-remove-game.ps1`, and the `--\s+"?<dir>` match in `ludusavi-setup-games.ps1`, to take the quoted path after `ludusavi-wait-game.ps1"` when it's present. Test with dry runs against the RimWorld shortcut, then recopy the scripts to `C:\Tools\ludusavi\` and compare hashes.

**96. Ludusavi upstream report.** Check first whether a release after v0.31.0 changed `is_downgraded_backup` (`src/scan/preview.rs`) or `ScannedFile::effective` (`src/scan/saves.rs`), and search the issues for "redirect downgrade". Repro, without touching real backups (any account, PowerShell):
```powershell
& {
  $t = "$env:TEMP\ludusavi-repro"; New-Item -ItemType Directory -Force "$t\cfg", "$t\backup", "$t\game\Saves" | Out-Null
  # config.yaml in $t\cfg: backup.path and restore.path = $t\backup; a customGames entry "ReproGame" with file "$t/game/Saves/*";
  # a redirect, kind bidirectional, source "$t/game", target "C:/DoesNotExist/game"
  Set-Content "$t\game\Saves\a.sav" 1
  C:\Tools\ludusavi\ludusavi.exe --config "$t\cfg" backup --force ReproGame
  Start-Sleep 2; Set-Content "$t\game\Saves\a.sav" 2
  C:\Tools\ludusavi\ludusavi.exe --config "$t\cfg" backup --ask-downgrade ReproGame   # expect: asks "backup is newer", though a.sav is newer
} 2>&1 | Tee-Object "$HOME\fu95-repro.txt"
```
File it with the output, the version, and the two functions quoted. Delete `$env:TEMP\ludusavi-repro` afterwards.

**102. A hand-found cover** (homelab, change). Upload the image to the server first (for example `scp cover.jpg homelab:~/`), then:
```bash
{
d="/mnt/hdd-4tb/media/music/A Silver Mt. Zion/“This Is Our Punk‐Rock,” Thee Rusted Satellites Gather + Sing, (2003)"
ls "$d" | grep -iE '^(cover|folder|front)\.' && echo 'STOP: a cover file already exists'
file -b ~/cover.jpg | grep -q JPEG && install -m 644 ~/cover.jpg "$d/cover.jpg"
file -b "$d/cover.jpg"
# Undo: rm "$d/cover.jpg"
} 2>&1 | tee ~/fu102-cover.txt
```
Then Quick scan in Navidrome. The folder name uses curly quotes and a non-ASCII hyphen: if `ls "$d"` fails, use `find /mnt/hdd-4tb/media/music/"A Silver Mt. Zion" -maxdepth 1 -type d`. The cleanup, once nothing is missed:
```bash
rm -r ~/navidrome-fix-20261205; rm ~/covers-before-20261205.txt ~/covers-after-20261205.txt ~/cover-sizes-20261205.txt ~/audio-touched-20261205.txt
```

## 3. Maintenance

**74. The Omen's Tailscale in unattended mode.** As `guest`, which owns tailscaled now:
```powershell
& {
  & 'C:\Program Files\Tailscale\tailscale.exe' set --unattended
  & 'C:\Program Files\Tailscale\tailscale.exe' debug prefs | Select-String ForceDaemon
} 2>&1 | Tee-Object "$HOME\fu74-unattended.txt"
```
Pass: `"ForceDaemon": true`, and `ssh homelab true` works from both accounts with `guest` signed out (sign in only as `alice` after a restart). Don't expect `alice`'s `tailscale status` to work: on the Surface, unattended mode still answers a non-owner's CLI with `401 … server mode` (2026-11-26, `docs/services/tailscale.md`). Undo: `tailscale set --unattended=false`.

**75. The 4 TB disk's read speed.** Read-only. Run it when the disk is otherwise idle. It reads 1 GiB at five offsets and at S02E01's own first block, and prints the SMART attributes that show wear. `smartctl` needs `smartmontools`, and USB enclosures need `-d sat`.
```bash
{
DEV=$(findmnt -no SOURCE /mnt/hdd-4tb)
SZ=$(( $(sudo blockdev --getsize64 "$DEV") / 4194304 ))   # size in 4 MiB blocks
for pc in 1 25 50 75 95; do echo "$pc%: $(sudo dd if="$DEV" of=/dev/null bs=4M count=256 skip=$(( SZ * pc / 100 )) iflag=direct 2>&1 | tail -1)"; done
F=$(find /mnt/hdd-4tb/media/anime -path '*Ranma*' -name '*S02E01*' -type f | head -1)
B=$(sudo filefrag -v -b4194304 "$F" | awk '$1=="0:"{gsub(/\.\./," ");print $4}')   # first physical 4 MiB block
echo "file offset: $(sudo dd if="$DEV" of=/dev/null bs=4M count=256 skip="$B" iflag=direct 2>&1 | tail -1)"
sudo smartctl -a -d sat /dev/$(lsblk -no PKNAME "$DEV") | grep -iE 'Model|Reallocated|Pending|Uncorrect|CRC|Power_On|Load_Cycle'
} 2>&1 | tee ~/fu75-disk-speed.txt
```
Pass: the outer offsets read at 75 MB/s or more, falling smoothly towards the inner ones, and the SMART counters (Reallocated, Pending, Uncorrectable) are 0. If the file's offset reads like its zone, it's geometry and nothing needs doing.

**76. Jellyfin hardware transcoding.** Check first (read-only):
```bash
{
sudo docker inspect jellyfin --format 'user={{.Config.User}}'
grep -E '^(UID|GID)=' ~/docker/jellyfin/.env
stat -c '%u:%g %n' ~/docker/jellyfin/config/data/subtitles ~/docker/jellyfin/config/log
getent group render video
sudo docker exec jellyfin /usr/lib/jellyfin-ffmpeg/vainfo --display drm --device /dev/dri/renderD128 2>&1 | head -3
} 2>&1 | tee ~/fu76-1-check.txt
```
`vainfo` should fail now, since the device isn't in the container. Then the change, after `cp -p docker-compose.yml docker-compose.yml.bak-YYYYMMDD`: add `devices: ["/dev/dri/renderD128:/dev/dri/renderD128"]` and `group_add: ["<render GID>"]` to the service, then `sudo docker compose up -d`. Run `vainfo` again (it should list the iHD driver), then select Intel QuickSync (QSV) in Dashboard → Playback → Transcoding with the codecs `vainfo` lists. Test: play something with burned-in subtitles in the browser and check that the new `FFmpeg.Transcode-*` log has `-hwaccel qsv` (or `vaapi`). Undo: restore the compose backup, `up -d`, and set acceleration back to None.

**77/78. Link or re-link a User's AniList account in Ani-Sync.** In the browser, as admin: Dashboard → Plugins → Ani-Sync. Pick the User, and set the provider dropdown to **AniList** (it starts on MyAnimeList). Press **Authorize** and open the link on a device with Tailscale connected. The link must start with `https://anilist.co/`. The person signs in with their own AniList account and approves the client. Ignore the "Success!" page, which shows even when linking fails, and press **Test Authentication**, which should show the AniList user name. Not around 02:30: the backup restart drops links not yet used. For a new User (78), first set Plan To Watch only on, rewatching on, and libraries `anime` and `anime_movies`. Afterwards, check that the User has an AniList token without printing it:
```bash
{
sudo cat ~/docker/jellyfin/config/plugins/configurations/jellyfin-ani-sync.xml | sed 's/></>\n</g' | grep -o -E '<(UserId|Name)>[^<]*<|<AccessToken>[^<]*<' | sed -E 's/<AccessToken>([^<]*)</AccessToken: \1/' | awk '/^AccessToken: /{print "AccessToken: <hidden, " length($0)-13 " chars>"; next} {print}'
sudo docker logs --since 1h jellyfin 2>&1 | grep -c 're-authenticate'
} 2>&1 | tee ~/fu77-1-check.txt
```
Each `UserId` should be followed by an `AniList` name and a token of about 1,000 characters. The count of `re-authenticate` lines should be 0 after a sync. Then add the next re-link date, a year on less a month, as a new follow-up.

**79. Alert on Ani-Sync's failures.** Read-only first: does Loki have Jellyfin's logs?
```bash
{
curl -s -G http://localhost:3517/loki/api/v1/label/container/values | grep -o '"jellyfin"'
curl -s -G http://localhost:3517/loki/api/v1/query_range --data-urlencode 'query=count_over_time({container="jellyfin"} |= "jellyfin_ani_sync" [24h])' | grep -o '"value":\[[^]]*\]' | tail -n 1
} 2>&1 | tee ~/fu79-1-check.txt
```
The label name (`container`) is a guess: check it against `config.alloy`. If the lines are there, add a Grafana alert rule on `count_over_time({container="jellyfin"} |~ "re-authenticate|Series not found|Could not find" [1h]) > 0`, sending to the ntfy contact point that already exists, if one does (see the monitoring page).

**83. Alert on failed subtitle extraction.** Manual check until the alert exists (read-only, last two days of logs):
```bash
{
L=$(ls -t ~/docker/jellyfin/config/log/log_*.log | head -2)
grep -h 'ffmpeg subtitle extraction failed' $L | grep -oE '/mnt/[^"\\]*\.(mkv|mp4|avi|m4v)' | sort -u | sed 's#^/mnt/hdd-4tb/media/##'
} 2>&1 | tee ~/fu83-check.txt
```
Each file listed: run the runbook's Check block (`docs/runbooks/subtitles-appear-late.md`) and look for cause 5. For the alert, do 79's Loki check first, then add a rule on `count_over_time({container="jellyfin"} |= "ffmpeg subtitle extraction failed" [24h]) > 0`. That can be a second query in 79's rule or a rule of its own.

**86. Sunshine on the Omen.** Do follow-up 74 first if any away-from-home test is planned. Read-only hardware check, as `alice` on the Omen. Note that `ProductName` says "Windows 10" on Windows 11, so read `EditionID` and the build:
```powershell
& {
  $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
  "$($cv.EditionID) $($cv.DisplayVersion) build $($cv.CurrentBuild).$($cv.UBR)"
  Get-WinSystemLocale | Select-Object Name, LCID | Out-String
  Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, CurrentHorizontalResolution, CurrentVerticalResolution | Out-String
  Get-PnpDevice -Class Monitor -PresentOnly | Select-Object FriendlyName, Status | Out-String
  pnputil /enum-devices /class Display
  winget list --accept-source-agreements | Select-String -Pattern 'Sunshine|Apollo|Vibepollo|Parsec|RustDesk|Virtual.?Display'
} 2>&1 | Tee-Object "$HOME\fu86-1-hardware.txt"
```
Then follow the Surface's steps on `docs/services/sunshine.md`:
- **Install:** the MSI, with the hash checked against GitHub's asset digest.
- **Tailnet-only:** the config keys and the firewall scope.
- **Display:** add the VDD only if the panel needs it.
- **Pairing:** add `192.0.2.11` as a second PC in VoidLink.

On a hybrid GPU, check in the log which encoder Sunshine picks. It captures only from the GPU driving the display.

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

**105. Does the Surface's Syncthing run with `alice`'s full admin token?** One read-only block, elevated (any account). The integrity-level reader was tested on the Omen (2026-12-06): it read its own process as Medium.
```powershell
& {
  Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class TokIL {
  [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(uint a, bool i, int pid);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool GetTokenInformation(IntPtr t, int c, IntPtr b, int l, out int r);
  [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthority(IntPtr sid, uint n);
  [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthorityCount(IntPtr sid);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  public static string Get(int pid) {
    IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return "OpenProcess failed " + Marshal.GetLastWin32Error();
    IntPtr t; if (!OpenProcessToken(p, 8, out t)) { int e = Marshal.GetLastWin32Error(); CloseHandle(p); return "OpenProcessToken failed " + e; }
    int len; GetTokenInformation(t, 25, IntPtr.Zero, 0, out len); IntPtr b = Marshal.AllocHGlobal(len);
    try {
      if (!GetTokenInformation(t, 25, b, len, out len)) return "GetTokenInformation failed " + Marshal.GetLastWin32Error();
      IntPtr sid = Marshal.ReadIntPtr(b); int n = Marshal.ReadByte(GetSidSubAuthorityCount(sid));
      int rid = Marshal.ReadInt32(GetSidSubAuthority(sid, (uint)(n - 1)));
      switch (rid) { case 0x2000: return "Medium"; case 0x3000: return "High"; case 0x4000: return "System"; default: return "0x" + rid.ToString("X4"); }
    } finally { Marshal.FreeHGlobal(b); CloseHandle(t); CloseHandle(p); }
  }
}
'@
  Get-CimInstance Win32_Process -Filter "Name='syncthing.exe'" | ForEach-Object {
    $o = Invoke-CimMethod -InputObject $_ -MethodName GetOwner
    "pid $($_.ProcessId) session $($_.SessionId) owner $($o.Domain)\$($o.User) integrity $([TokIL]::Get([int]$_.ProcessId))"
  }
} 2>&1 | Tee-Object "$HOME\fu105-1.txt"
```
High means the hole is real. The fix exists since follow-up 66 (2026-12-06, the Omen): `tools/syncthing-boot-task.ps1` now installs `tools/syncthing-launch.ps1` in `C:\ProgramData\SyncthingBoot` and points the task at it, and it replaces a task that runs `syncthing.exe` directly. On the Surface:
- Pull the repo, then back up the task: `Export-ScheduledTask 'Syncthing (save sync)' | Out-File "$HOME\syncthing-task.bak-YYYYMMDD.xml" -Encoding unicode`.
- Run the script **signed in as `alice`, elevated**, first without and then with `-Apply`. `-User` from another account is refused (follow-up 106).
- Pass: both `syncthing.exe` at Integrity `Medium`, `launch.log` with `started pid … (reduced token)`, homelab connected, `ludusavi` idle. Then reboot with only `ShreyasJenner` signed in and check `launch.log` again.
- Undo: `Register-ScheduledTask 'Syncthing (save sync)' -Xml (Get-Content "$HOME\syncthing-task.bak-YYYYMMDD.xml" -Raw) -Force`, elevated as `alice`, then delete `C:\ProgramData\SyncthingBoot`.

Medium means the Omen's result doesn't carry over to a task with a trigger. Record that on `docs/services/syncthing.md` and in the incident note.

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

**91. Wrap Tsukihime in Ludusavi.** On the Surface as `alice`, in a normal PowerShell. The setup is on `docs/services/syncthing.md`, in the Tsukihime bullet. Read-only first, with Firefox closed:
```powershell
& {
  $l = (New-Object -ComObject WScript.Shell).CreateShortcut("$env:USERPROFILE\Desktop\Tsukihime.lnk")
  "shortcut: $($l.TargetPath) $($l.Arguments) | start in: $($l.WorkingDirectory) | window: $($l.WindowStyle)"
  "firefox running: " + [bool](Get-Process firefox -ErrorAction SilentlyContinue)
  "== preview"; & C:\Tools\ludusavi\ludusavi.exe backup --preview "tsukiweb-public"
  "== backups"; Get-ChildItem 'C:\GameSaves\ludusavi\tsukiweb-public' -Directory | Sort-Object CreationTime | ForEach-Object { "  $($_.Name)" }
} 2>&1 | Tee-Object "$HOME\fu91-1-check.txt"
```
Decide these first. The commands below are untested drafts:
- **The end of a session.** `wrap` backs up when its command exits, which is when the server window closes. Firefox may still have the site's storage open then, and Firefox's storage is SQLite. So either:
  - **a rule:** close Firefox first, then the server window; or
  - **a change to `start-tsukiweb.cmd`:** run the server in the background, open Firefox, wait for Firefox to exit, then stop the server. `start /wait` on Firefox returns at once if Firefox is already running, and whether it waits on the Store app's alias at all is Unverified.
- **The restore before a session** writes into the Firefox profile. It must not run while Firefox is open. The script's "server already running" branch opens Firefox and exits at once, so a wrapped run there would restore with Firefox open.
- **The manifest path** names this Surface's profile folder. `…/Profiles/*.default-release/storage/default/http+++localhost+5173` (Ludusavi paths take globs) would also match on the Omen. Back up `vn-manifest.yaml` first, then check with `ludusavi find "tsukiweb-public"` and a `--preview`.

The shortcut change itself. Back up the `.lnk` first:
```powershell
& {
  $p = "$env:USERPROFILE\Desktop\Tsukihime.lnk"; $bak = "$HOME\ludusavi-retired-shortcuts-$(Get-Date -Format yyyyMMdd)"
  New-Item -ItemType Directory -Force $bak | Out-Null; Copy-Item $p "$bak\Tsukihime.lnk"; "backup: $bak\Tsukihime.lnk"
  $l = (New-Object -ComObject WScript.Shell).CreateShortcut($p)
  $l.TargetPath = 'C:\Tools\ludusavi\ludusavi.exe'
  $l.Arguments = 'wrap --name "tsukiweb-public" --force --ask-downgrade --gui -- "C:\Windows\System32\cmd.exe" /c "C:\Tools\tsukiweb\start-tsukiweb.cmd"'
  $l.WorkingDirectory = 'C:\Games\tsukiweb-public'; $l.IconLocation = 'C:\Tools\tsukiweb\icon.ico,0'; $l.Save()
  $l = (New-Object -ComObject WScript.Shell).CreateShortcut($p); "now: $($l.TargetPath) $($l.Arguments)"
} 2>&1 | Tee-Object "$HOME\fu91-2-shortcut.txt"
```
Undo: `Copy-Item "$HOME\ludusavi-retired-shortcuts-<date>\Tsukihime.lnk" "$env:USERPROFILE\Desktop\Tsukihime.lnk" -Force`.

Check: play a session and end it the agreed way. A new `backup-…` should then appear in `C:\GameSaves\ludusavi\tsukiweb-public`, and the next `--preview` should report the saves as unchanged. `sunshine-sync-apps.ps1` (dry run) should then list Tsukihime as `new`. The quoted `cmd.exe` path after `--` is what its pattern needs.

**80. The leftover MyAnimeList entry in Ani-Sync.** In Dashboard → Plugins → Ani-Sync, set the provider dropdown to MyAnimeList, clear Client ID and Client Secret, and press Save. Check, printing only names and the lengths of values:
```bash
sudo cat ~/docker/jellyfin/config/plugins/configurations/jellyfin-ani-sync.xml | sed 's/></>\n</g' | grep -o -E '<(Name|ClientSecret)>[^<]*<' | awk -F'[<>]' '$2=="ClientSecret"{print "ClientSecret: " length($3) " chars"; next} {print $2 ": " $3}'
```
`Mal` should show `ClientSecret: 0 chars`, or not appear at all.

**34. CGNAT check** (no change, a fact to record). On the server, `curl -s https://ifconfig.me; echo`; in the ISP's app, the WAN/Internet IP. Compare them by eye and don't paste either one. The same means a public IPv4 (no CGNAT); a `100.64.x.x`–`100.127.x.x` WAN address means CGNAT.

**11. More Kuma monitors** (tick "Kuma Alert" on each):
- `https://drive.example.com/status.php`
- `https://gitea.example.com/api/healthz`
- `https://journal.example.com/healthz`
- `https://ntfyhub.example.com/v1/health`
- `https://grafana.example.com/api/health`
- `https://dasha.example.com`
- `http://localhost:9917/healthcheck` (Euro-Office)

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
- 27: delete the `ND_LISTENBRAINZ_*` lines in Navidrome's compose.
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

**109. cAdvisor's image** (homelab). Read-only first: the running version, and what the registries offer:
```bash
{
sudo docker exec cadvisor /usr/bin/cadvisor --version 2>&1 | head -1
sudo docker image inspect -f '{{.Created}} {{join .RepoDigests " "}}' gcr.io/cadvisor/cadvisor:latest
for t in latest v0.61.1; do printf '%-8s gcr.io ' "$t"; sudo docker manifest inspect gcr.io/cadvisor/cadvisor:$t >/dev/null 2>&1 && echo yes || echo no; done
for t in latest v0.61.1; do printf '%-8s ghcr.io ' "$t"; sudo docker manifest inspect ghcr.io/google/cadvisor:$t >/dev/null 2>&1 && echo yes || echo no; done
} 2>&1 | tee ~/fu109-1.txt
```
Then pin the newest tag that exists (`cp -p docker-compose.yml docker-compose.yml.bak-YYYYMMDD`, `image: <registry>/cadvisor:v0.61.1`), `sudo docker compose up -d cadvisor`, and check that Prometheus still scrapes it (`cadvisor` target up) and the cAdvisor dashboards fill. Undo: copy the backup back and `up -d cadvisor`.

**110. Syncthing 2.2.x on homelab** (after follow-up 93's `playtime` folder works). Read the 2.2.x release notes. Then:
```bash
{
cd ~/docker && sudo ./stacks.sh update syncthing
sudo docker exec syncthing syncthing --version
curl -s http://127.0.0.1:8384/rest/noauth/health
sudo docker exec syncthing syncthing cli show connections | grep -E '"connected"|"clientVersion"'
} 2>&1 | tee ~/fu110-1.txt
```
Check: health `OK`, both laptops connect, no folder errors in the GUI. Roll back: pin `syncthing/syncthing:2.1.7` in the compose file and `sudo docker compose up -d`.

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
