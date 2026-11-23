# Jellyfin

```
Status:     live
Host:       homelab
Exposure:   tailnet-only (intended); 8167/tcp and 7461/udp are published on 0.0.0.0, so also reachable from the home LAN
URL:        https://movies.example.com
Config:     ~/docker/jellyfin/ (docker-compose.yml, .env, config/, cache/)
Depends on: the media folders on the 4 TB HDD
Per-User:   no; one instance, an account per User
Verified:   2026-11-23 (five films' external subtitles); 2026-11-19 (mounts, library paths, playback); the rest 2026-10-28
```

## What it's for

Watching movies, TV and anime, as separate libraries.

## Why this one

For watching movies. [Navidrome](navidrome.md) stays the music server; Jellyfin is only for video.

## How it's set up

- Image `jellyfin/jellyfin` (untagged, so `latest`), `user: ${UID}:${GID}` (1000), host port `8167` → `8096`, and `7461/udp` → `7359/udp` for client discovery.
- `./config` (including plugins) and `./cache` are bind mounts. `extra_hosts: host.docker.internal:host-gateway`.
- **Identity mounts** (read-only, host path = container path): `/mnt/hdd-4tb/media/{anime,anime_movies,tv_shows,movies}`, set in `.env` as `MEDIA_PATH_1` to `MEDIA_PATH_4`. **Library paths in Jellyfin are these full paths**, not `/media` ([2026-09-04](../incidents/2026-09-04-jellyfin-symlinked-show-not-found.md)). Verified 2026-11-19: the four libraries point at exactly these folders.
- **The media is hardlinks, not symlinks.** TV and anime were converted on 2026-10-22, and movies and anime movies on 2026-11-01. The mounts that only existed so that symlinks resolved were removed on 2026-11-19, along with their `MEDIA_SYMLINK_PATH_1..3` variables. Backups: `docker-compose.yml.bak-20261119`, `.env.bak-20261119`. Before the change, the four folders held 0 symlinks. After it, 0 links dangle inside the container, `/health` is `Healthy`, and a film, an episode and an anime movie play (user, 2026-11-19). **A symlink added to `media/` now dangles inside Jellyfin**, so use hardlinks ([runbook](../runbooks/media-file-missing-in-container.md)).
- **Naming:** series folders `<Title> (<Year>) [tvdbid-<id>]`, seasons `Season 01`, episodes `… - S01E01 - …`. Jellyfin matches on `SxxExx` and the `[tvdbid-…]` tag.
- **External subtitles must start with the video's file name**, for example `Parasite (2019).en.srt` next to `Parasite (2019).mp4`. The `.en` sets the language. A subtitle with any other name is ignored, with no warning..
- **The TheTVDB plugin is installed** (`config/plugins/TheTVDB_24.0.0.0`), for anime episode numbering.
- Uptime Kuma checks `http://localhost:8167/health`.
- **Not backed up on purpose:** the TV, anime and movie files are too large. `config/` is backed up with `~/docker`.

## Gaps

- **The discovery port is published as `7461`**, not `7359`, so apps on the LAN probably can't find the server automatically. Typing the address works. It's set by `UDP_HOST_PORT` in `.env`.

## Runbooks

- [Jellyfin shows wrong or missing episodes](../runbooks/jellyfin-wrong-episode-metadata.md)
- [Media libraries are empty, or nothing runs, after a reboot](../runbooks/media-libraries-empty-after-reboot.md)
- [A container says a media file is missing](../runbooks/media-file-missing-in-container.md)

## Incidents

- [2026-09-04: symlinked show not found](../incidents/2026-09-04-jellyfin-symlinked-show-not-found.md)
- [2026-10-02: media libraries empty after the HDD mounted late](../incidents/2026-10-02-media-libraries-empty-after-late-hdd-mount.md)
- [2026-10-13: one MP4 wouldn't play](../incidents/2026-10-13-jellyfin-mp4-wont-play.md)
- [2026-10-22: anime season misidentified](../incidents/2026-10-22-jellyfin-anime-season-misidentified.md)
