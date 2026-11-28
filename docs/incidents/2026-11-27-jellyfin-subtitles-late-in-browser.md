# Jellyfin's subtitles took about 40 s to appear in the browser

- **Date:** 2026-11-27
- **Status:** resolved (2026-11-27). One season is a separate problem: its subtitles fail to extract at all (follow-up 81).
- **Service:** [Jellyfin](../services/jellyfin.md)
- **Runbook:** [Subtitles appear late, or only after a while](../runbooks/subtitles-appear-late.md)
- **Source:** verified on homelab, 2026-11-27 (`~/jf-subdelay-1.txt` to `~/jf-subdelay-6.txt`; the extraction run and the tests in `~/jf-subextract-progress.txt` and `~/jf-subextract-done-1.txt` to `~/jf-subextract-done-6.txt`)

## Symptom

In a web browser, anime episodes showed no subtitles for about 40 s after pressing play. Then they appeared, in sync. A seek to 10 minutes showed them at once, and so did going back to the start. The user saw it on several anime series. It was reported on Ranma ½ (2024) S02E01.

## Cause

When a browser plays an episode with embedded text subtitles, Jellyfin (server `12.2.0`) extracts them with ffmpeg the first time and caches them in `config/data/subtitles/`. It extracts every subtitle track in one ffmpeg run, and that run reads the whole file, because subtitle packets are spread through the MKV. On the 4 TB USB HDD, reading 1.1 GB takes about 35 s. Once a file is in the cache, its subtitles appear at once. The cache is reused only while a `.meta` file matches the video's size and mtime, so a file that's replaced is extracted again.

- Playback (an `FFmpeg.Remux` log) started at `08:13:30.340` UTC. `ffmpeg subtitle extraction completed` for tracks 21–70 was logged at `08:14:05.890`, 35.5 s later.
- `dd if=<the file> of=/dev/null bs=4M iflag=direct`, with nothing else running: `… copied, 36.499 s, 31.7 MB/s`. The disk read alone accounts for the wait.
- Only 15 of the 991 anime video files had cached subtitles. Every other episode would wait the same way on its first play.

## Ruled out

| Hypothesis | Probe | Result |
|---|---|---|
| Font attachments being extracted first | ffprobe of S02E01 | no `attachment` streams, only `subrip` |
| Transcoding or burned-in subtitles, CPU only | `config/log/FFmpeg.*`, `encoding.xml` | `FFmpeg.Remux-…`, not `Transcode`. Video is copied, so hardware acceleration (`none`, `devices=null`) doesn't matter here |
| The browser slow to draw the subtitles | log timestamps against what the user saw | the wait matched the server-side extraction, and cached subtitles appeared at once |
| The disk on a USB 2.0 link | `/sys/bus/usb/devices/*/speed` | `5000 Mbps  USB HDD` |
| Other I/O competing for the disk | `/proc/diskstats` busy time over 10 s | `544 ms of 10000` (5%) |
| A fragmented file | `filefrag` | S02E01 is in `19 extents` (about 60 MB each). A sample of 15 anime files had 10–25 MB per extent |

**Not explained:** a raw read of the disk 400 GiB in (`dd if=/dev/sda1 … skip=100000 iflag=direct`) gave `75.5 MB/s`, but the S02E01 file read at 31.7 MB/s. The file may sit on slower inner tracks. That is follow-up 75. Even at 75 MB/s the wait would be about 15 s, so the fix doesn't depend on it.

## Fix

The official **Subtitle Extract** plugin pre-extracts embedded subtitles into the same cache, with a scheduled task and, optionally, during library scans.

1. Backup: `cp -a ~/docker/jellyfin/config/plugins ~/jellyfin-plugins.bak-20261127`.
2. Installed from Dashboard → Plugins → Catalog (version `8.0.0.0`), then `sudo docker restart jellyfin`.
3. Check: `/health` is `Healthy`, `config/plugins/Subtitle Extract_8.0.0.0` exists, the log shows `Loaded plugin: "Subtitle Extract" "8.0.0.0"`, and nothing was logged at `ERR` or `WRN` after the restart.
4. Settings (user, in the UI): **extract during library scan is on**, so new files are extracted when the library scan finds them. The **Extract Subtitles** task has **no trigger** by default, and none was added. A daily trigger is only safe once a second run has shown that the task skips files already in the cache; otherwise it would re-read all the media every day.
5. Plan: run the task once by hand in the daytime. The first run reads every library file (anime alone is 961 GB), roughly 4–9 h at this disk's speed. The nightly backup stops Jellyfin, which would kill a run that's still going at 02:30. Afterwards, check that an episode never played before (Ranma ½ S02E02) shows subtitles at once in the browser.
6. **First run started** 2026-11-27 at about 19:28 UTC (11:28 PST), by hand from the Scheduled Tasks list (the ▶ is on the task's row, not on its trigger page). The subtitle cache grew from `418` files (19:28:09) to `494` (19:29:16), so the task is writing (`~/jf-subextract-progress.txt`). That leaves about 15 h before the 02:30 backup stops Jellyfin, more than the 4–9 h the run is expected to take.
7. **First run finished:** `"Extract Subtitles" Completed after 340 minute(s) and 2 seconds` at `2026-11-28 01:07:57` UTC (17:07 PST). The cache went from `418` files to `15840` (`999` items, `11G`). **25 files failed** (below).
8. **Test, passed:** Ranma ½ S02E02 doesn't count, because it had been played at 09:01 UTC that morning, before the run. **S02E06** had never been played, and its only extractions were the task's, at 22:57–22:59 UTC. Played in the browser at 01:33:15 UTC, its subtitles showed at once (user), and nothing was extracted after the playback start.
9. **Second run skips cached files:** started by hand at about 01:33:49 UTC, `Completed after 0 minute(s) and 10 seconds`, and the cache stayed at `15840` files. It retried the 25 failed files, which failed again within those 10 s. The 4 TB disk read `1188 MB` in the next 60 s, which is accounted for by S02E06's remux reading ahead through the file.
10. **Daily trigger at 12:00 UTC** (04:00 PST, 05:00 PDT), set by the user in the UI. The container runs on UTC (`date` gives `UTC +0000`), and the host on `Etc/UTC`, so a trigger's time is UTC. The backup runs at about 02:34 PST (10:34 UTC).
11. **The cache is kept out of restic:** an empty `config/data/subtitles/.nobackup`, created at 17:41 PST, owned `1323:1323` like its folder (the script runs `--exclude-if-present .nobackup` on both of its backups). It's 11 GB that the task rebuilds in about 6 h. Nothing to back up first, since this only adds a file. Undo: `sudo rm ~/docker/jellyfin/config/data/subtitles/.nobackup`.

Undo: Dashboard → Plugins → Subtitle Extract → Uninstall, then `sudo docker restart jellyfin`. The cached files in `config/data/subtitles/` are harmless, and Jellyfin re-creates any that are deleted.

## Found on the way

- The S02E01 file reads at less than half the disk's raw speed (follow-up 75).
- Jellyfin has no hardware acceleration: the host has `/dev/dri/renderD128` (Intel Core Ultra 5 225), but the container has no devices and `HardwareAccelerationType` is `none`. A real transcode, such as Re:Zero S03 in AV1 on a device without AV1 decoding, runs on the CPU (follow-up 76).
- The `FFmpeg.*` logs are owned by UID `1323`, but the Jellyfin page says the container runs as `1000`. Not checked yet (follow-up 76).
- The server-wide settings XMLs are in `config/config/` (for example `config/config/encoding.xml`), not in `config/`.
- **One season's subtitles never appear in the browser** (user). The task's extraction failed for all its episodes: one subtitle stream is one this ffmpeg can't read, and it failed the whole run. The files were remuxed without it.
- Ani-Sync logged `(AniDb) Could not lookup using absolute episode number 15 (reason: no mapping covers that episode within tvdbseason 2)` and `(AniList) Could not update anime status` at 20:04 UTC, when Ranma ½ S02E03 was watched. That's the second-cour weak spot the [Ani-Sync research](../research/jellyfin-ani-sync.md) describes. Not looked into.
- `config/data/subtitles/` is owned by a UID with no entry on the host (`stat` prints `UNKNOWN:UNKNOWN`). The `.nobackup` made with `chown --reference` came out `1323 1323`, the same UID as the `FFmpeg.*` logs, which adds to the UID question in follow-up 76.
- Jellyfin's logs and its scheduled task times are in UTC, not the host's Pacific time.
