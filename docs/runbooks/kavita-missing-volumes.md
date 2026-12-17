# Kavita shows fewer books or volumes than are on disk

## Symptom

- A series in Kavita is missing volumes or books that are in its folder on the host.
- A series shows under a name that isn't its own, such as a reading list ("Mystery Writers of America Top 100 …").
- The volumes switch between scans: one scan shows v01–v25, the next only v26.

## Check

Run on homelab. Replace `<lib>` with the library's folder in the container (`/manga`, `/lns`, `/books`, `/wns`), `<host dir>` with the same folder on the host, `<library>` with its name in Kavita (`Classics`), and `<title>` with a word from the series.

```bash
mkdir -p ~/paste-out; {
echo '--- files on the host and in the container'
find '<host dir>' -type f -ipath '*<title>*' | wc -l
sudo docker exec kavita find '<lib>' -type f -ipath '*<title>*' | wc -l
echo '--- what Kavita stored: series | folder | volume | chapter | file'
sudo python3 - "$HOME/docker/kavita/config/kavita.db" '<library>' <<'EOF'
import sys, sqlite3
db = sqlite3.connect('file:%s?mode=ro' % sys.argv[1], uri=True)
for r in db.execute('''SELECT s.Name, s.FolderPath, v.Name, c.Range, f.FilePath
        FROM Series s JOIN Library l ON s.LibraryId = l.Id
        LEFT JOIN Volume v ON v.SeriesId = s.Id LEFT JOIN Chapter c ON c.VolumeId = v.Id
        LEFT JOIN MangaFile f ON f.ChapterId = c.Id
        WHERE l.Name = ? ORDER BY s.Name, v.Name''', (sys.argv[2],)):
    print(' | '.join(str(x) for x in r))
EOF
echo '--- scanner: a series bound to one folder, volumes removed'
sudo sh -c "grep -h -E 'Volume cleanup|FolderPath to' $HOME/docker/kavita/config/logs/kavita*.log" | tail -20
echo '--- EPUBs: collections left (book libraries)'
epub-drop-sets --dry-run '<host dir>'
} 2>&1 | tee ~/paste-out/kavita-missing-check.txt
```

## Likely causes

1. **One series in two folders.** The file names in two folders parse to the same series. Kavita binds a series to one folder and drops the other folder's volumes at each scan. The log shows `Updating <series> FolderPath to …` and `Volume cleanup code was trying to remove a volume with a file still existing on disk`.
2. **An EPUB's reading lists taken as its series** (Book libraries). Kavita takes the last `belongs-to-collection` as the series and the last `group-position` as the volume, and ignores `collection-type`. Standard Ebooks lists reading lists (`set`) after the series, so books land under a list's name. Books with the same list position collapse into one: the database shows several files with the same series, volume and chapter. `epub-drop-sets --dry-run` prints `would drop N: …` for those books.
3. **The files aren't in the container**: the counts differ. Go to [A container says a media file is missing](media-file-missing-in-container.md).

## Fix

- **Cause 1:** move all the files into one folder (`mv`, same disk, so hardlinks stay hardlinks), and remove the empty folder. Then scan the library.
- **Cause 2:** back up the folder outside the library (`cp -a '<host dir>'/. ~/kavita-<lib>.bak-YYYYMMDD/`), run `epub-drop-sets '<host dir>'`, and check that a rerun prints only `unchanged`. Then scan the library (Libraries → ⋯ → Scan Library). Undo: `cp -a ~/kavita-<lib>.bak-YYYYMMDD/. '<host dir>'/`.

## Related incidents

- [2026-11-01: only the last volume showed, because the series was split across two folders](../incidents/2026-11-01-kavita-series-split-across-two-folders.md) (cause 1)
- [2026-11-23: classic novels filed under reading-list names, one Sherlock Holmes book shown for eight](../incidents/2026-11-23-kavita-classics-filed-under-reading-lists.md) (cause 2)
