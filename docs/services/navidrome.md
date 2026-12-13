# Navidrome

```
Status:     live
Host:       homelab
Exposure:   tailnet-only (intended); 4533 is published on 0.0.0.0, so it's also reachable from the home LAN
URL:        https://music.example.com
Config:     ~/docker/navidrome/ (docker-compose.yml; data/ → /data: database, cache, navidrome.toml)
Depends on: the music library on the 4 TB HDD (/mnt/hdd-4tb/media/music, read-only)
Per-User:   no; one instance, an account per User
Verified:   2026-12-13 (ListenBrainz off); 2026-12-08 (version 0.65.0); 2026-12-05 (cover art, Last.fm); 2026-11-18 (lyrics); 2026-11-14 (version and album grouping); the rest 2026-10-28
```

## What it's for

Streams the music library to the browser and to phones through Subsonic clients.

## Why this one

Lightweight, music-only, and it speaks the Subsonic API, so many iOS clients work with it (play:Sub, Substreamer, Amperfy). It was compared with Jellyfin on 2026-07-18 and kept for music. [Jellyfin](jellyfin.md) came later for video only.

Synced lyrics (`.lrc` files next to the tracks) were researched on 2026-10-30, and again on 2026-11-03 for Japanese and Chinese songs: [Research: synced lyrics](../research/synced-lyrics.md). Since 2026-11-03, [LRCGET web](lrcget.md) writes them, and Navidrome reads them from its read-only mount with no change. Only Subsonic apps (Amperfy, play:Sub, Feishin…) get them, though: the web player shows embedded lyrics only (Known issues).

## How it's set up

- Image `deluan/navidrome:latest` (0.65.0 since 2026-12-08; 0.64.2 on 2026-11-14), port `4533`, networks `navidrome_default` and `music`. `music` is a leftover from Maloja; nothing else is on it.
- Mounts: `~/docker/navidrome/data → /data`, and `/mnt/hdd-4tb/media/music → /music` (read-only).
- Settings (env, 2026-10-28):
  - `ND_SCANSCHEDULE=1h`: new albums appear within the hour.
  - `ND_AGENTS=lastfm`: scrobbling goes to **Last.fm**, configured per account in the UI. Set explicitly, so 0.65.0's new default (`deezer,listenbrainz`) doesn't apply here.
  - `ND_LISTENBRAINZ_ENABLED=false` (from `LISTENBRAINZ_ENABLED` in `.env`, 2026-12-13). Keep the line: without it Navidrome turns ListenBrainz on, pointing at the public `api.listenbrainz.org` ([0.65.0 defaults](https://github.com/navidrome/navidrome/blob/v0.65.0/conf/configuration.go#L1105-L1106)). It pointed at [Maloja](maloja.md) until then (follow-up 27, done).
  - `ND_SESSIONTIMEOUT=24h`, `ND_LOGLEVEL=info`, `ND_LYRICSPRIORITY=.lrc,.txt,embedded`.
- **Albums are grouped by `MUSICBRAINZ_ALBUMID` first**, and by album artist + album + version + release date only when a track has no release ID. That's Navidrome's default since 0.55 (`PID.Album`); there's no `ND_PID_*` override (2026-11-14). So two editions of one album split into two albums, and a track with no disc tag shows under "Disc 0": see the [runbook](../runbooks/navidrome-album-split-or-disc-0.md). A compilation still needs `albumartist="Various Artists"`. Folders don't affect grouping.
- **Cover art** comes from the album folder first, then from art embedded in a track, then from Last.fm. That's the default `ND_COVERARTPRIORITY`: `cover.*, folder.*, front.*, embedded, external`. So a small `cover.jpg` hides bigger embedded art. By hand: `curl -L https://coverartarchive.org/release/<MUSICBRAINZ_ALBUMID>/front-1200 -o cover.jpg`, then a Quick scan.
- beets was used for manual tag fixes; its files are now in `/mnt/hdd-4tb/media/beets`. Since 2026-11-14, single fixes are done with `metaflac` on the host.
- Uptime Kuma checks `http://localhost:4533/ping`.
- **Since 0.65.0, Recently Added sorts by scan time** (`RecentlyAddedBy=scan`), no longer by the files' oldest birth time. An existing library keeps its album grouping (`PID.Album`) as a per-library override, so album IDs didn't change. Movement numbers need a full scan. The update also fixed several security issues ([0.65.0 notes](https://github.com/navidrome/navidrome/releases/tag/v0.65.0)).

## Known issues

**The web player shows no `.lrc`/`.txt` lyrics**, only synced lyrics embedded in the file's tags ([2026-11-18](../incidents/2026-11-18-navidrome-web-player-ignores-lrc.md)). It reads the song's `lyrics` database field instead of asking the server, and that field comes only from embedded tags. Subsonic apps get the sidecar lyrics through `getLyricsBySongId`. This is an upstream limitation ([navidrome#4148](https://github.com/navidrome/navidrome/issues/4148)), waiting on the new web interface or [PR #5733](https://github.com/navidrome/navidrome/pull/5733): follow-up 51. If an app such as Amperfy misses lyrics for a track whose `.lrc` was added later, resync the app's library first.

**Last.fm gives no album or artist images.** Every `album.getInfo` and `artist.getInfo` call fails with `last.fm error(33): Pro Required` on the configured `ND_LASTFM_APIKEY` (2026-12-05; 115 artist failures in 72 h). Navidrome gives up after 8 tries (`Artwork: Retry budget exhausted … settled="recorded absent"`). An album with no local art shows no cover, and artist pictures stay empty. This is left as is on purpose: no Last.fm Pro. Local `cover.jpg` files cover the albums. Still without art: *808s & Heartbreak* and A Silver Mt. Zion *"This Is Our Punk-Rock,"…* (follow-up 102).

Albums put together from several copies can have mixed tags, so they split or show a Disc 0 ([runbook](../runbooks/navidrome-album-split-or-disc-0.md)). Still affected on 2026-11-14: Glaston *I Am Whole* and Stevie Wonder *Songs in the Key of Life* (Disc 0), and Sigur Rós *( )* (split). This is follow-up 44.

## Runbooks

- [Media libraries are empty, or nothing runs, after a reboot](../runbooks/media-libraries-empty-after-reboot.md)
- [A compose or `.env` change didn't take effect](../runbooks/compose-change-didnt-take-effect.md)
- [Navidrome splits an album or shows a Disc 0](../runbooks/navidrome-album-split-or-disc-0.md)

## Incidents

- [2026-10-02: media libraries empty after the HDD mounted late](../incidents/2026-10-02-media-libraries-empty-after-late-hdd-mount.md)
- [2026-11-18: the web player shows no lyrics from `.lrc` files](../incidents/2026-11-18-navidrome-web-player-ignores-lrc.md) (open)
