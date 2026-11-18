# Navidrome's web player shows no lyrics for tracks with only a `.lrc` file

- **Date:** 2026-11-18
- **Status:** open (waiting on upstream: follow-up 51)
- **Service:** [Navidrome](../services/navidrome.md), [LRCGET web](../services/lrcget.md)
- **Runbook:** none; first occurrence
- **Source:** verified on homelab, 2026-11-18 (`~/nd-lyrics-{1,2}.txt`), Navidrome 0.64.2.

## Symptom

In Firefox, Navidrome's web player said no lyrics were found for tracks that have a same-named `.lrc` file next to the FLAC. Some of these files were downloaded by hand and some by LRCGET. The test track was Lupe Fiasco, *NAOMI* (`Lupe Fiasco - Drill Music in Zion/107- NAOMI.flac`). Other tracks had shown lyrics in the web player. At first, Amperfy didn't show NAOMI's lyrics either.

## Cause

**The web player can't show lyrics from `.lrc` files.** Upstream considers this a limitation, not a bug. The web player doesn't ask the server for lyrics. It reads the song's `lyrics` field, which the scanner fills only from tags embedded in the file, and it shows only synced lyrics from that field ([playerReducer.js](https://github.com/navidrome/navidrome/blob/master/ui/src/reducers/playerReducer.js)). Navidrome reads `.lrc` and `.txt` files only when a Subsonic client asks for them (`getLyricsBySongId`).
- The maintainer's position is in [navidrome#4148](https://github.com/navidrome/navidrome/issues/4148): the current web player won't get this, and it waits for the web interface being rewritten. Later reports were closed as duplicates ([#5531](https://github.com/navidrome/navidrome/issues/5531)), and [#6191](https://github.com/navidrome/navidrome/issues/6191) (0.64.0) reports the same symptom.
- [PR #5733](https://github.com/navidrome/navidrome/pull/5733) would make the web player load lyrics through `getLyricsBySongId`. It was open and unmerged on 2026-11-18, with no maintainer decision.

The tracks that did show lyrics in the web player have them embedded in their tags: 514 tracks have embedded synced lyrics.

## Ruled out

- **The file isn't where Navidrome looks, or can't be read:** Navidrome looks for the audio path with `.lrc` in place of the extension. `ls` inside the container listed `/music/Lupe Fiasco - Drill Music in Zion/107- NAOMI.lrc`, `-rw-r--r-- 1000 1000`.
- **The file isn't parsed as synced (encoding, BOM, no timestamps):** the first bytes are `[00:04.08] Can you see it?…` (no BOM). `getLyricsBySongId` returned `structuredLyrics … synced="true"` with `<line start="4080">Can you see it? You see it</line>…`.
- **The lyrics are in the database but the player's lyrics panel is off:** the track's `media_file.lyrics` is `[]`.
- **A setting:** `ND_LYRICSPRIORITY=.lrc,.txt,embedded` is set in the container.
- **Control:** A$AP Rocky, *LVL*, which has embedded synced lyrics, shows its lyrics in the same Firefox web player.

## Amperfy

Navidrome lists `songLyrics` (`"versions":[1,2]`), which Amperfy needs before it asks for lyrics. When rechecked the same day, Amperfy showed lyrics for both LVL and NAOMI. The earlier miss was most likely Amperfy reusing a result from before the `.lrc` was written (2026-11-04). At `ND_LOGLEVEL=info`, Navidrome logs no API requests (0 lyrics lines in 30 minutes), so this couldn't be confirmed. If it happens again, resync the library in Amperfy before debugging the server.

## Fix

None on the server. The user chose to wait for upstream and use a Subsonic app (Amperfy) for lyrics. Options considered and not taken:
- **Embed the `.lrc` into each FLAC's `LYRICS` tag** (about 1,900 tracks), turn on LRCGET's embedding, and rescan. This would work today, but it writes to the audio files.
- **[navidrome-webui-lyric-fix](https://github.com/yige233/navidrome-webui-lyric-fix)** replaces Navidrome's web player code with a build from a 14-star project, served through a CDN or a proxy rewrite. It had no 0.64.2 build, and it would run with the user's session.

Close this incident when a Navidrome release has a web player that shows NAOMI's `.lrc` lyrics (follow-up 51).

## Checking a track

Run on homelab. Set `SONG` to part of the title. An empty `lyrics` column (`[]`) means the web player shows nothing, whatever files are on disk:
```bash
SONG='naomi'
sudo docker exec navidrome sqlite3 -readonly /data/navidrome.db "select id, path, substr(lyrics,1,80) from media_file where title like '%$SONG%' and missing=0 limit 3;"
```
For what Subsonic apps get, see block 1 in `~/nd-lyrics-1.txt`: `getLyricsBySongId`, with the password read by `read -rs` and passed on stdin.
