# Jellyfin

```
Status:     live
Host:       homelab
Exposure:   tailnet-only (intended); 8167/tcp is published on 0.0.0.0, so also reachable from the home LAN
URL:        https://movies.example.com
Config:     ~/docker/jellyfin/ (docker-compose.yml, .env, config/, cache/); Ani-Sync alert: /usr/local/sbin/anisync-alert.sh,
            /etc/systemd/system/anisync-alert.{service,timer}, /etc/anisync-alert.env
Depends on: the media folders on the 4 TB HDD; for Ani-Sync, AniList, the ARM API and the anime-lists XML on GitHub
Per-User:   no; one instance, an account per User
Verified:   2026-12-12 (Ani-Sync's provider entries and its failure alert); 2026-11-27 (Re:ZERO S02 remuxed, its 25 episodes extracted without errors; Subtitle Extract's first and second runs, a never-played episode's subtitles, the cache's `.nobackup`; version 12.4.0 on the `:12` tag; Ani-Sync 4.7.0.0 loaded, its settings, and a sync to AniList; Subtitle Extract plugin loaded, subtitle cache, encoding settings); 2026-11-24 (published ports); 2026-11-23 (five films' external subtitles); 2026-11-19 (mounts, library paths, playback); the rest 2026-10-28
```

## What it's for

Watching movies, TV and anime, as separate libraries.

## Why this one

For watching movies. [Navidrome](navidrome.md) stays the music server; Jellyfin is only for video.

Research: [Ani-Sync, automatic AniList sync for anime](../research/jellyfin-ani-sync.md) (2026-11-27). Adopted the same day: Jellyfin went to 12.4 for the stable Ani-Sync 4.7, which syncs watched anime to each linked User's AniList. Its weak spot is a second cour on one TVDB season, which lands on the first cour's AniList entry (#201).

## How it's set up

- Image `jellyfin/jellyfin:12`, `user: ${UID}:${GID}` (1000), host port `8167` → `8096` (`TCP_HOST_PORT`/`TCP_CONTAINER_PORT` in `.env`).
- **No discovery port (since 2026-11-24, follow-up 24).** It had been published as `7461/udp` → `7359/udp`. It was dropped rather than fixed: Jellyfin is tailnet-only, LAN discovery doesn't cross Tailscale, follow-up 4 will bind published ports to `127.0.0.1` anyway, and a broadcast probably isn't forwarded into a bridge-network container. Apps connect by typing `https://movies.example.com`. The compose line `${UDP_HOST_PORT}:${UDP_CONTAINER_PORT}/udp` and both `.env` variables are gone. After the recreate, `docker port` shows only `8096/tcp -> 8167`, nothing listens on UDP `7359` or `7461`, and `/health` is `Healthy` locally and returns 200 through Caddy. Backups: `docker-compose.yml.bak-20261124`, `.env.bak-20261124`.
- `./config` (including plugins) and `./cache` are bind mounts. `extra_hosts: host.docker.internal:host-gateway`.
- **Identity mounts** (read-only, host path = container path): `/mnt/hdd-4tb/media/{anime,anime_movies,tv_shows,movies}`, set in `.env` as `MEDIA_PATH_1` to `MEDIA_PATH_4`. **Library paths in Jellyfin are these full paths**, not `/media` ([2026-09-04](../incidents/2026-09-04-jellyfin-symlinked-show-not-found.md)). Verified 2026-11-19: the four libraries point at exactly these folders.
- **The media is hardlinks, not symlinks.** TV and anime were converted on 2026-10-22, and movies and anime movies on 2026-11-01. The mounts that only existed so that symlinks resolved were removed on 2026-11-19, along with their `MEDIA_SYMLINK_PATH_1..3` variables. Backups: `docker-compose.yml.bak-20261119`, `.env.bak-20261119`. Before the change, the four folders held 0 symlinks. After it, 0 links dangle inside the container, `/health` is `Healthy`, and a film, an episode and an anime movie play (user, 2026-11-19). **A symlink added to `media/` now dangles inside Jellyfin**, so use hardlinks ([runbook](../runbooks/media-file-missing-in-container.md)).
- **Naming:** series folders `<Title> (<Year>) [tvdbid-<id>]`, seasons `Season 01`, episodes `… - S01E01 - …`. Jellyfin matches on `SxxExx` and the `[tvdbid-…]` tag.
- **External subtitles must start with the video's file name**, for example `Parasite (2019).en.srt` next to `Parasite (2019).mp4`. The `.en` sets the language. A subtitle with any other name is ignored, with no warning..
- **The TheTVDB plugin is installed** (`config/plugins/TheTVDB_24.0.0.0`), for anime episode numbering.
- **The Subtitle Extract plugin is installed** (`config/plugins/Subtitle Extract_8.0.0.0`, since 2026-11-27). On a file's first play in a browser, Jellyfin extracts all its embedded subtitles in one ffmpeg run that reads the whole file. From the USB HDD (31.7 MB/s for Ranma ½ S02E01), that kept subtitles off screen for about 40 s ([2026-11-27](../incidents/2026-11-27-jellyfin-subtitles-late-in-browser.md)). The plugin's **Extract Subtitles** task fills the cache in `config/data/subtitles/` ahead of time. **Extract during library scan is on**, so new files are covered when the scan finds them. The task has a **daily trigger at 12:00 UTC** (04:00 PST, 05:00 PDT; the container runs on UTC). A run on a full cache takes seconds, because it skips cached files (10 s on 2026-11-28). The first run took 340 min, from 15 of 991 anime files cached (3.1 MB) to 999 items (15,840 files, 11 GB). Keep any long manual run clear of the backup at about 02:34 Pacific: the backup stops Jellyfin, which kills a running task. **The cache is kept out of restic** by an empty `config/data/subtitles/.nobackup`, since the task rebuilds it. **One track ffmpeg can't read loses a file all its subtitles:** Jellyfin extracts every text track in one run, and a failed run deletes them all. Matroska's `S_TEXT/WEBVTT` is one such codec ID. Nothing alerts on a new file like that (follow-up 83). Backup of the plugin folder before the install: `~/jellyfin-plugins.bak-20261127`.
- **Pinned to the `:12` tag since 2026-11-27** (it was untagged `latest`), so `stacks.sh update` brings 12.x releases but not a 13.0. Ani-Sync needs a build whose `targetAbi` is at or below the server's version, and its first stable 12.x build came 7 weeks after Jellyfin 12.0. **Before moving to 13**, check that Ani-Sync's [manifest](https://raw.githubusercontent.com/vosmiic/jellyfin-ani-sync/master/manifest.json) has a 13.x build. The update from 12.2.0 to 12.4.0 (2026-11-27) kept TheTVDB 24 and Subtitle Extract 8 loaded, with no errors. Backups: `docker-compose.yml.bak-20261127` and the whole of `config/` in `~/jellyfin-config.bak-20261127` (773 MB, checked identical with `diff -rq` while Jellyfin was stopped). Rolling back means the `12.2` tag and that `config/` copy.
- **The Ani-Sync plugin is installed** (`config/plugins/Ani-Sync_4.7.0.0`, since 2026-11-27), from the repository `https://raw.githubusercontent.com/vosmiic/jellyfin-ani-sync/master/manifest.json`. It sends each finished anime episode to the AniList account its Jellyfin User has linked ([research](../research/jellyfin-ani-sync.md)).
  - **Settings:** API endpoint `https://movies.example.com`, with Callback Redirect URL left empty. Ticking watched updates providers is **on**, so marking an episode played also syncs it. NSFW is off, and User pages are off.
  - **Per User:** Plan To Watch only is on, so only shows already on that User's Planning or Watching list are updated, and a new show must be added to Planning by hand (user's choice, 2026-11-27). Rewatching is on, and the libraries are `anime` and `anime_movies` only.
  - **Linked:** only `bob-jellyfin` (2026-11-27), and it stays the only one: no other User will be on AniList (user, 2026-12-12; follow-up 78, closed as not needed). Linking or re-linking: the admin picks the User on the plugin page, picks **AniList** in the provider dropdown, presses Authorize, and sends the link. It must be opened on a device with Tailscale connected. Then press **Test Authentication**, which shows the AniList user name. **The provider dropdown starts on MyAnimeList**: with it left there, Authorize makes a `myanimelist.net` link, and the client ID and secret are saved under MAL (2026-11-27).
  - **The AniList API client** is registered on the user's AniList account, with the redirect `https://movies.example.com/AniSync/authCallback`. An AniList client can't be deleted. `/AniSync/apiUrlTest` answers "This is the correct URL." both locally and through Caddy, so no extra Caddy route is needed.
  - **Secrets:** `config/plugins/configurations/jellyfin-ani-sync.xml` holds `<ANILIST_CLIENT_SECRET>` and one `<ANILIST_ACCESS_TOKEN>` per User, in plain text. Only ever print it filtered, with secret values replaced by their length. It's in the nightly restic snapshots with the rest of `~/docker`. The real secret's only other copy is the AniList developer page. It has no MAL entry (verified 2026-12-12, follow-up 80): the file has one provider entry, `AniList`, with one client ID and one secret. The leftover MAL entry from the first Authorize was already gone by the file's last write, 2026-11-27 01:37, probably the Save made after switching the dropdown to AniList. The copy made for that check, `jellyfin-ani-sync.xml.bak-20261212`, was deleted the same day (user), so the file is the only copy on the host.
  - **AniList tokens last a year and can't be refreshed.** After that, the User's sync stops, with only a "please manually re-authenticate" line in Jellyfin's log. `bob-jellyfin` must re-link by 2027-10-27 (follow-up 77). Since 2026-12-12 that line, and Ani-Sync's other failures, send a push ([Ani-Sync failure alert](#ani-sync-failure-alert)).
  - **Matching, as tested on 2026-11-27:** Re:ZERO S01E01 went from its TVDB ID through the anime-lists XML to AniDB 11370, the right first-season entry. It was skipped, because that entry wasn't on Planning. Ticking BOCCHI THE ROCK! episode 9 set the Planning entry's progress to 9. Each run logs the path it took, as `jellyfin_ani_sync` lines: `sudo docker logs --since 30m jellyfin 2>&1 | grep jellyfin_ani_sync`. The daily "AniSync Update Anime List" task keeps the XML in the cache. A later-season episode and an anime movie weren't tested, and no backfill has been run.
- **Server settings XMLs are in `config/config/`** (for example `encoding.xml`). **No hardware acceleration:** `HardwareAccelerationType` is `none` and no `/dev/dri` device is passed in, although the host has `renderD128`. A real transcode runs on the CPU (follow-up 76). Browsers mostly get a remux (`FFmpeg.Remux-*` logs), with the video copied.
- Uptime Kuma checks `http://localhost:8167/health`.
- **Not backed up on purpose:** the TV, anime and movie files are too large. `config/` is backed up with `~/docker`.

### Ani-Sync failure alert

Since 2026-12-12 (follow-up 79), `anisync-alert.timer` runs `/usr/local/sbin/anisync-alert.sh` as root every 15 minutes (`OnCalendar=*:0/15`, `Persistent=true`). The script reads `docker logs --since <last run> --until <now> jellyfin`, keeps the `jellyfin_ani_sync` lines that mean a sync failed, and sends up to 5 of them to Kuma's ntfy topic, titled "Ani-Sync: N problem line(s)". The time of the last run is in `/var/lib/anisync-alert/since`. It sends through `http://localhost:10230`, like the [Wi-Fi alert](../hosts/homelab.md), so it doesn't depend on DNS or Caddy. It reads the container's log, not Loki, since alerts don't come from the [monitoring stack](monitoring.md). The repo copy of the script is [`anisync-alert.sh`](../runbooks/anisync-alert.sh).

- **What alerts:** any plugin `[ERR]` line; `re-authenticate`, `Series not found`, `Could not find next season` and `Could not find OVA`; and "is not authenticated" or "does not exist in the plugins config" for the Users in `ALERT_USERS` (only `bob-jellyfin`, `5554d572-…`).
- **What doesn't, on purpose** (seen in the log, 2026-11-27 to 2026-12-12):
  - `(AniList) Could not update anime status` right after "Provider reports episode already watched; not updating" on the same thread (the `[N]` field). The plugin logs it every time it skips an episode already marked watched, so it isn't a failure (5 of 5 so far). The same line without "already watched" before it still alerts.
  - `(AniDb) Could not lookup using absolute episode number`: the plugin then looks up by season offset and finds the entry.
  - "not authenticated" for `jellyfin-admin`, which has a config entry and no token, and "does not exist in the plugins config" for `shreyas-jellyfin`. Neither is on AniList (follow-up 78).
- **Gaps:** recreating the container (`stacks.sh update`) drops its log, so lines between the last run and the recreate are never read. The backup's stop and start keeps the log.
- **Secrets:** `/etc/anisync-alert.env` (root, `600`) holds `NTFY_TOKEN=<NTFY_TOKEN>`, a token labelled `anisync-alert` for `alice`, and `NTFY_TOPIC=<KUMA_TOPIC>`, copied from `/etc/wifi-rate-check.env`.
- **Tested 2026-12-12:** a dry run over the whole log since 2026-11-01 kept one line, the 2026-11-27 `Could not find authentication details` error, and none of the 5 false alarms. A run with `SINCE` set to that date sent it, and the push arrived on the phone as `[09:32:39] [ERR] [35]: Could not find authentication details, please authenticate the plugin first` (user).
- **Check by hand, sending nothing:** `sudo env SINCE=2026-12-01T00:00:00Z DRY=1 /usr/local/sbin/anisync-alert.sh`.
- **Send a test push:** `sudo systemd-run --wait -p EnvironmentFile=/etc/anisync-alert.env -E SINCE=2026-11-01T00:00:00Z /usr/local/sbin/anisync-alert.sh`.
- **Undo:** `sudo systemctl disable --now anisync-alert.timer`, then `sudo docker exec ntfy ntfy token remove alice "$(sudo grep -o 'tk_[A-Za-z0-9]*' /etc/anisync-alert.env)"`, then `sudo rm /etc/anisync-alert.env /usr/local/sbin/anisync-alert.sh /etc/systemd/system/anisync-alert.{service,timer}`, `sudo rm -r /var/lib/anisync-alert` and `sudo systemctl daemon-reload`.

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
- [2026-11-27: subtitles took about 40 s to appear in the browser](../incidents/2026-11-27-jellyfin-subtitles-late-in-browser.md): first-play extraction from the USB HDD; Subtitle Extract pre-extracts them, daily
