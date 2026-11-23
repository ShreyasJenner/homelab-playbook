# Kavita filed classic novels under reading-list names, and showed one Sherlock Holmes book for eight

- **Date:** 2026-11-23
- **Status:** resolved
- **Service:** Kavita (Classics library, type Book, over `media/books`)
- **Runbook:** [Kavita shows fewer books or volumes than are on disk](../runbooks/kavita-missing-volumes.md)
- **Source:** verified on homelab, 2026-11-23 (`~/kavita-books-{1,2,3a,3b}.txt`).

## Symptom

Some of the Sherlock Holmes books were missing from the Classics library. Cards were named after book lists, like "The Crime Writers' Association Top 100 Crime Novels of All Time", instead of book titles (user). All 11 EPUBs, from Standard Ebooks, were copied on 2026-11-13, the day the library was set up.

## Cause

Standard Ebooks tags each book with its series and with every reading list it is on, all as EPUB 3 `belongs-to-collection`. *A Study in Scarlet* has `Sherlock Holmes` (`collection-type` `series`, `group-position` 1), `Haycraft-Queen Cornerstones` (`set`) and `Mystery Writers of America Top 100 Mysteries of All Time` (`set`, position 3). Kavita doesn't read `collection-type`. It takes the **last** `belongs-to-collection` as the series and the **last** `group-position` as the volume, whichever collection that position refines (`Kavita.Services/BookService.cs` `ParseInfo`, `develop`, read 2026-11-23).

Kavita's database (read-only query of `kavita.db`) showed the result:

```
Mystery Writers of America Top 100 Mysteries of All Time | /books/Sherlock Holmes | 3 | -100000 | …/arthur-conan-doyle_the-valley-of-fear.epub
… the same series, volume 3 and chapter for 7 more Sherlock books …
The Crime Writers’ Association Top 100 Crime Novels of All Time | /books/Sherlock Holmes | 32 | -100000 | …/the-hound-of-the-baskervilles.epub
The Guardian’s 100 Best Novels of All Time (2026) | /books/Crime and Punishment | 69 | -100000 | …/crime-and-punishment_constance-garnett.epub
White Fang | /books/White Fang | -100000 | White Fang | …/jack-london_white-fang.epub
```

The MWA list ranks the Sherlock Holmes stories together at 3, so eight books ended with the same series and volume, and Kavita showed them as one. *The Hound of the Baskervilles* ends with the CWA list, so it became a series of its own. *White Fang* has no collections, so Kavita used its title.

## Ruled out

- **Files not where Kavita looks:** 11 EPUBs on the host and 11 in the container, none at the library root, one folder per book.
- **Permissions:** `docker exec kavita find /books -type f ! -readable` printed nothing.
- **Unreadable EPUBs:** every OPF parsed, and the log had no errors for `/books`.
- **Not scanned:** every nightly scan since logged `Skipping /books/Sherlock Holmes as it hasn't changed since last scan`, and the database held all 11 files.
- **A series bound to the wrong folder** (as on [2026-11-01](2026-11-01-kavita-series-split-across-two-folders.md)): each series' `FolderPath` was its files' folder.

## Fix

New tool [`tools/epub-drop-sets.py`](../../tools/epub-drop-sets.py) (`epub-drop-sets <epub or folder>…`, `--dry-run`): it removes each collection typed `set` and the metas that refine it, rewriting the EPUB in place. The rest of the OPF stays byte-identical, and so do the zip order (`mimetype` first, stored) and the file mode. On homelab, after a backup to `~/kavita-books.bak-20261123/`, it dropped 2–4 lists from each of the 10 tagged books and left *White Fang* alone. A rerun reported all 11 `unchanged`. Each Sherlock book now has only `Sherlock Holmes` with positions 1–9, *Crime and Punishment* has no collection, and every zip tests clean.

After a library scan, Kavita showed one *Sherlock Holmes* series with all 9 books, and *Crime and Punishment* under its own title (user, 2026-11-23).

Undo: `cp -a ~/kavita-books.bak-20261123/. /mnt/hdd-4tb/media/books/`.

## Left over

- Every new Standard Ebooks download carries the same tags. Run `epub-drop-sets <folder>` on the laptop before the `rsync`, or on `media/books/<folder>` on the server after it.
- The reading lists are gone from these EPUBs. Kavita never used them, and the originals are in the backup and on standardebooks.org.
- `~/kavita-books.bak-20261123/` (a few MB) can be deleted once the books have been read in for a while.
- Upstream, Kavita ignoring `collection-type` is a bug (EPUB 3: `set` is "a grouping of related works", not a series). Not reported.
