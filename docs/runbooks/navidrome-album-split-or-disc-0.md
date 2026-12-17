# Navidrome splits an album or shows a Disc 0

## Symptom

- An album's tracks are out of order, and some sit under a "Disc 0" heading.
- An album appears twice: most tracks in one, and one or a few tracks in a duplicate with the same title and artist.

This is usually an album put together from several copies with different tags.

## Check

On homelab, read-only. Set `A` to a word from the album and `R` to a word from its artist:

```bash
mkdir -p ~/paste-out; {
A='take care'; R='drake'
echo '--- navidrome version and grouping overrides'
sudo docker exec navidrome /app/navidrome --version
sudo docker exec navidrome printenv | grep -E '^ND_(PID|SCANNER)' || echo 'none in env'
echo '--- tags per file'
sudo docker exec -e A="$A" -e R="$R" navidrome sh -c 'find /music -type f -ipath "*$R*$A*" \( -iname "*.flac" -o -iname "*.mp3" -o -iname "*.m4a" -o -iname "*.opus" \) | sort | while IFS= read -r f; do echo "== $f"; ffprobe -v error -show_entries format_tags -of flat "$f" | grep -iE "\.(album|album_?artist|disc|discnumber|track|date|musicbrainz_album_?id)="; done'
echo '--- what navidrome grouped'
sudo docker exec navidrome sqlite3 -readonly /data/navidrome.db "select album_id, disc_number, track_number, mbz_album_id, path from media_file where album like '%$A%' and album_artist like '%$R%' and missing=0 order by album_id, disc_number, track_number;"
} 2>&1 | tee ~/paste-out/navidrome-album-check.txt
```

To find every affected album in the library:

```bash
sudo docker exec navidrome sqlite3 -readonly /data/navidrome.db "select album_artist, album, count(*), sum(disc_number=0) from media_file where missing=0 group by album_id having sum(disc_number=0)>0 and sum(disc_number>0)>0 order by 1,2;"
sudo docker exec navidrome sqlite3 -readonly /data/navidrome.db "select album_artist, album, count(distinct album_id), count(*), group_concat(distinct mbz_album_id) from media_file where missing=0 group by lower(album_artist), lower(album) having count(distinct album_id)>1 order by 1,2;"
```

The first query lists albums that mix disc 0 with numbered discs. The second lists albums with the same title and album artist split into several albums.

## Likely causes

1. **A track has no disc tag** while the others do. Navidrome stores it as disc 0 and shows a "Disc 0" section. *Told apart by:* the tag dump shows no `disc` line for that track.
2. **Tracks carry different `MUSICBRAINZ_ALBUMID`s** (two editions of the same album). Since 0.55, Navidrome groups by the release ID first, then falls back to album artist + album + version + release date. *Told apart by:* two values in `mbz_album_id`. A typical way this happens: an album's missing tracks are added later from a copy tagged for a bigger edition.
3. **No release ID, and the album, album artist or date differs** between tracks (for example `Take Care` vs `Take Care (Deluxe)`, or one track with album artist `Drake feat. …`). *Told apart by:* empty `mbz_album_id`, and the tag dump shows the differing field.
4. **Navidrome hasn't re-read the files** since the tags were changed. *Told apart by:* the `media_file` row disagrees with the tag dump. A quick scan in the UI fixes it.

## Fix

The files belong to the host user, and `/usr/bin/metaflac` is on the host, so no `sudo` is needed. Back up outside the library.

```bash
B=~/navidrome-fix-$(date +%Y%m%d); mkdir -p "$B"
cp -p "<file>.flac" "$B/<name>.flac.bak-$(date +%Y%m%d)"
```

- **Cause 1:** `metaflac --set-tag=DISCNUMBER=1 --set-tag=DISCTOTAL=1 "<file>.flac"`. On a multi-disc album, work out each track's disc from the release on MusicBrainz first.
- **Cause 2:** pick the release that has all the tracks (look it up at `https://musicbrainz.org/release/<id>`), then on every track:
  ```bash
  metaflac --remove-tag=MUSICBRAINZ_ALBUMID "<file>.flac"
  metaflac --set-tag=MUSICBRAINZ_ALBUMID=<release id> "<file>.flac"
  ```
  Retag the files that carry the wrong release, even if that's most of them. Retagging the album changes Navidrome's album ID, so the album's stars and play counts may reset (not yet tested).
- **Cause 3:** set the differing tag to match the rest, the same way.
- **Cause 4:** Quick scan in the UI (the activity icon, top right), or a full scan if a removed album still shows.

Then run a Quick scan and check the album in Navidrome. Undo: copy the backups back with `cp -p`.

Folders don't matter to Navidrome's grouping. Moving tracks into one folder is a tidy-up, not a fix.

## Related incidents

