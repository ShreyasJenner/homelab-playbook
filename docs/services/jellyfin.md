# Jellyfin

```
Status:     live
Host:       homelab
Exposure:   tailnet-only (intended); 8167/tcp is published on 0.0.0.0, so also reachable from the home LAN
URL:        https://movies.example.com
Config:     ~/docker/jellyfin/ (docker-compose.yml, .env, config/, cache/)
Depends on: the media folders on the 4 TB HDD
Per-User:   no; one instance, an account per User
Verified:   2026-11-27 (Subtitle Extract plugin loaded, subtitle cache, encoding settings, version 12.2.0); 2026-11-24 (published ports); 2026-11-23 (five films' external subtitles); 2026-11-19 (mounts, library paths, playback); the rest 2026-10-28
```

## What it's for

Watching movies, TV and anime, as separate libraries.

## Why this one

For watching movies. [Navidrome](navidrome.md) stays the music server; Jellyfin is only for video.

Research: [Ani-Sync, automatic AniList sync for anime](../research/jellyfin-ani-sync.md) (2026-11-27). Nothing syncs to AniList yet. Ani-Sync is worth a trial, but its stable 4.7 needs Jellyfin 12.4, so the plan is to update Jellyfin first; a second cour on one TVDB season lands on the first cour's AniList entry (#201).

## How it's set up

- Image `jellyfin/jellyfin` (untagged, so `latest`), `user: ${UID}:${GID}` (1000), host port `8167` → `8096` (`TCP_HOST_PORT`/`TCP_CONTAINER_PORT` in `.env`).
- **No discovery port (since 2026-11-24, follow-up 24).** It had been published as `7461/udp` → `7359/udp`. It was dropped rather than fixed: Jellyfin is tailnet-only, LAN discovery doesn't cross Tailscale, follow-up 4 will bind published ports to `127.0.0.1` anyway, and a broadcast probably isn't forwarded into a bridge-network container. Apps connect by typing `https://movies.example.com`. The compose line `${UDP_HOST_PORT}:${UDP_CONTAINER_PORT}/udp` and both `.env` variables are gone. After the recreate, `docker port` shows only `8096/tcp -> 8167`, nothing listens on UDP `7359` or `7461`, and `/health` is `Healthy` locally and returns 200 through Caddy. Backups: `docker-compose.yml.bak-20261124`, `.env.bak-20261124`.
- `./config` (including plugins) and `./cache` are bind mounts. `extra_hosts: host.docker.internal:host-gateway`.
- **Identity mounts** (read-only, host path = container path): `/mnt/hdd-4tb/media/{anime,anime_movies,tv_shows,movies}`, set in `.env` as `MEDIA_PATH_1` to `MEDIA_PATH_4`. **Library paths in Jellyfin are these full paths**, not `/media` ([2026-09-04](../incidents/2026-09-04-jellyfin-symlinked-show-not-found.md)). Verified 2026-11-19: the four libraries point at exactly these folders.
- **The media is hardlinks, not symlinks.** TV and anime were converted on 2026-10-22, and movies and anime movies on 2026-11-01. The mounts that only existed so that symlinks resolved were removed on 2026-11-19, along with their `MEDIA_SYMLINK_PATH_1..3` variables. Backups: `docker-compose.yml.bak-20261119`, `.env.bak-20261119`. Before the change, the four folders held 0 symlinks. After it, 0 links dangle inside the container, `/health` is `Healthy`, and a film, an episode and an anime movie play (user, 2026-11-19). **A symlink added to `media/` now dangles inside Jellyfin**, so use hardlinks ([runbook](../runbooks/media-file-missing-in-container.md)).
- **Naming:** series folders `<Title> (<Year>) [tvdbid-<id>]`, seasons `Season 01`, episodes `… - S01E01 - …`. Jellyfin matches on `SxxExx` and the `[tvdbid-…]` tag.
- **External subtitles must start with the video's file name**, for example `Parasite (2019).en.srt` next to `Parasite (2019).mp4`. The `.en` sets the language. A subtitle with any other name is ignored, with no warning..
- **The TheTVDB plugin is installed** (`config/plugins/TheTVDB_24.0.0.0`), for anime episode numbering.
- **The Subtitle Extract plugin is installed** (`config/plugins/Subtitle Extract_8.0.0.0`, since 2026-11-27). On a file's first play in a browser, Jellyfin extracts all its embedded subtitles in one ffmpeg run that reads the whole file. From the USB HDD (31.7 MB/s for Ranma ½ S02E01), that kept subtitles off screen for about 40 s ([2026-11-27](../incidents/2026-11-27-jellyfin-subtitles-late-in-browser.md)). The plugin's **Extract Subtitles** task fills the cache in `config/data/subtitles/` ahead of time. **Extract during library scan is on**, so new files are covered when the scan finds them. The task has **no trigger** (the default). Add one only after a second run shows that it skips files already cached. Keep any manual run clear of 02:30: the nightly backup stops Jellyfin, which kills a running task. Before the first run, 15 of 991 anime files were cached (3.1 MB). Backup of the plugin folder before the install: `~/jellyfin-plugins.bak-20261127`.
- **Server settings XMLs are in `config/config/`** (for example `encoding.xml`). **No hardware acceleration:** `HardwareAccelerationType` is `none` and no `/dev/dri` device is passed in, although the host has `renderD128`. A real transcode runs on the CPU (follow-up 76). Browsers mostly get a remux (`FFmpeg.Remux-*` logs), with the video copied.
- Uptime Kuma checks `http://localhost:8167/health`.
- **Not backed up on purpose:** the TV, anime and movie files are too large. `config/` is backed up with `~/docker`.

## Runbooks

- [Jellyfin shows wrong or missing episodes](../runbooks/jellyfin-wrong-episode-metadata.md)
- [Media libraries are empty, or nothing runs, after a reboot](../runbooks/media-libraries-empty-after-reboot.md)
- [A container says a media file is missing](../runbooks/media-file-missing-in-container.md)
- [Subtitles appear late, or only after a while](../runbooks/subtitles-appear-late.md)

## Incidents

- [2026-09-04: symlinked show not found](../incidents/2026-09-04-jellyfin-symlinked-show-not-found.md)
- [2026-10-02: media libraries empty after the HDD mounted late](../incidents/2026-10-02-media-libraries-empty-after-late-hdd-mount.md)
- [2026-10-13: one MP4 wouldn't play](../incidents/2026-10-13-jellyfin-mp4-wont-play.md)
- [2026-10-22: anime season misidentified](../incidents/2026-10-22-jellyfin-anime-season-misidentified.md)
- [2026-11-27: subtitles took about 40 s to appear in the browser](../incidents/2026-11-27-jellyfin-subtitles-late-in-browser.md) (open): first-play extraction from the USB HDD; Subtitle Extract installed, first run pending
