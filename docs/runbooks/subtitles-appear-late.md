# Subtitles appear late, or only after a while

## Symptom

- In Jellyfin, an episode or film plays, but its subtitles appear only after tens of seconds. When they do appear, they're in sync.
- A second play of the same file, or a seek after the subtitles have appeared, shows them at once.
- Most often in a web browser, on files with embedded subtitles (anime MKVs).

Subtitles that are always a fixed amount early or late are a different problem: the subtitle track's own timing. So are subtitles that **never** appear. For one season, extraction fails outright (`ffmpeg subtitle extraction failed` in the log, follow-up 81).

## Check

Run on homelab right after reproducing it. Set `F` to the file's path on the host.

```bash
{
F='<path to the video on the host>'
D=~/docker/jellyfin/config
L=$(ls -t $D/log/log_*.log | head -1)
echo '--- playback start and extraction end for this file'
ls -t $D/log/FFmpeg.* | head -2
grep -F "$(basename "$F")" "$L" | grep -E 'TranscodeManager|extraction completed' | cut -c1-31 | sort -u | sed -n '1p;$p'
echo '--- streams: subtitle codecs, attachments'
sudo docker exec jellyfin /usr/lib/jellyfin-ffmpeg/ffprobe -v error -show_entries stream=index,codec_type,codec_name -of compact "$F" | grep -vE 'codec_type=(video|audio)' | head -20
echo '--- disk read of the file (page cache bypassed)'
sudo dd if="$F" of=/dev/null bs=4M iflag=direct 2>&1 | tail -1
echo '--- Subtitle Extract installed?'; ls $D/plugins
echo "cached items: $(sudo find $D/data/subtitles -mindepth 2 -maxdepth 2 -type d | wc -l)"
} 2>&1 | tee ~/subs-late-check.txt
```

- If the time from the playback start to `extraction completed` roughly equals the `dd` time, the subtitles waited for extraction (cause 1).
- If the `FFmpeg.*` log is a `Transcode` one with `subtitles=` in its command, they're being burned in (cause 3).

## Likely causes

1. **First-play extraction from a slow disk.** Jellyfin extracts every embedded subtitle track in one ffmpeg run that reads the whole file. On the 4 TB USB HDD that's about 30–75 MB/s, so a 1 GB episode waits 15–40 s. The Subtitle Extract plugin pre-extracts them. If it's installed, check that its task has run since the file was added. **A replaced file is extracted again:** the cache is only reused while its `.meta` file matches the video's size and modification time, so a replaced file waits on its first play, unless a library scan (with extract during scan on) has handled it already.
2. **Font attachments being extracted** (ASS subtitles with embedded fonts). It shows up as `attachment` streams in ffprobe.
3. **Burned-in subtitles while transcoding.** The client can't show the subtitle format, so Jellyfin draws it into the video. Without hardware acceleration that's slow, and every seek restarts it.
4. **The disk is slower than usual**, or busy with something else, which makes 1 and 2 slower. Compare the `dd` time with the Ranma ½ S02E01 baseline (31.7 MB/s) and check `/proc/diskstats`.

## Fix

- **Cause 1:** let the plugin's **Extract Subtitles** task run (Dashboard → Scheduled Tasks → ▶ on the task's row), or wait for its daily run at 12:00 UTC (04:00 PST). With the cache full, a run takes seconds: it skips cached files (10 s on 2026-11-28). From an empty cache it took 340 min. Don't run a long one across the backup at about 02:34 Pacific (10:34 UTC in winter): the backup stops Jellyfin and kills the task. A single file is fixed by playing it once. Check that the task did run: `grep -h '"Extract Subtitles" Completed' ~/docker/jellyfin/config/log/log_*.log | tail -3`.
- **Cause 3:** in the client's playback settings, check the subtitle burn-in option, or use a client that draws the subtitles itself (Jellyfin Media Player, the iOS app). Hardware acceleration is follow-up 76.
- **Cause 4:** see follow-up 75 for checking the disk.

## Related incidents

- [2026-11-27: subtitles took about 40 s to appear in the browser](../incidents/2026-11-27-jellyfin-subtitles-late-in-browser.md)
