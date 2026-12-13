# Kavita

```
Status:     live (since 2026-08-15)
Host:       homelab
Exposure:   tailnet-only (intended); 5000 is published on 0.0.0.0, so also reachable from the home LAN
URL:        https://manga.example.com
Config:     ~/docker/kavita/ (docker-compose.yml, .env, config/)
Depends on: media/manga, media/lns, media/books and media/wns on the 4 TB HDD
Per-User:   no; one instance, an account per User
Verified:   2026-12-12 (Ctrl Alt Resign and Angel Densetsu covers and first pages); the rest 2026-11-27
```

## What it's for

Reading manga, light novels, web novels and public-domain classic novels, through Kavita's PWA.

## Why this one

Compared with Komga, Stump, Mango and Atsumeru on 2026-08-15. Kavita handles manga, ebooks and comics in one app, with OIDC and OPDS. Its AniList/MAL scrobbling needs the paid Kavita+ add-on ($4/month on 2026-11-26), which isn't bought, so nothing is scrobbled. Panels (iOS) needs a paid tier for self-hosted servers, so the PWA is used instead.

Research: [Kavita with AniList scrobbling, or an alternative](../research/kavita-alternatives.md) (2026-10-30, 2026-11-26). Decision: stay on Kavita without scrobbling, and migrate to BookOrbit if its AniList sync ([#2335](https://github.com/bookorbit/bookorbit/issues/2335)) ships and passes the note's gate. Revisit in 2027-03.

## How it's set up

- Image `jvmilazz0/kavita:latest`, port `5000`, `TZ` from `.env`.
- Mounts (all read-only apart from config). The compose file reads each host path from a `*_DIR_PATH` variable in `.env` (`${LN_DIR_PATH}:/lns:ro`), so a new mount needs a variable as well as a compose line:

  | Host | `.env` variable | Container |
  |---|---|---|
  | `~/docker/kavita/config` | `CONFIG_DIR_PATH` | `/kavita/config` |
  | `/mnt/hdd-4tb/media/manga` | `MANGA_DIR_PATH` | `/manga` |
  | `/mnt/hdd-4tb/media/lns` | `LN_DIR_PATH` | `/lns` |
  | `/mnt/hdd-4tb/media/books` | `BOOKS_DIR_PATH` | `/books` (since 2026-11-13) |
  | `/mnt/hdd-4tb/media/wns` | `WN_DIR_PATH` | `/wns` (since 2026-11-13) |

  An unused `MANGA_RAW_DIR_PATH` (`media/manga_raw`), which no compose line read, was removed from `.env` on 2026-11-13 (user).
- **Classic novels** are EPUBs downloaded by hand on the laptop, from Standard Ebooks ("Compatible epub", proofread and with clean metadata) or Project Gutenberg ("EPUB3"), one folder per book. **Before copying, run [`tools/epub-drop-sets.py`](../../tools/epub-drop-sets.py)** (linked as `~/.local/bin/epub-drop-sets` on both) on the folder: `epub-drop-sets <folder>`. Standard Ebooks tags each book with every reading list it is on (`belongs-to-collection` typed `set`), and Kavita would take the last list as the series (see Known issues). The tool removes those lists and keeps the real series. They're copied with `rsync -rt --chmod=D775,F664 <folder>/ homeserver:/mnt/hdd-4tb/media/books/`. The library over `/books` is of type Book, so Kavita uses its EPUB reader and takes each book's title and author from the EPUB's metadata. Verified 2026-11-13: the first books showed up in Kavita (user). Verified 2026-11-23: after `epub-drop-sets` on the server, the 9 Sherlock Holmes books showed as one series, volumes 1–9 (user).
- **Web novels** go to `media/wns/<series>/`, one folder per series, in volume EPUBs, since reading apps can't open one EPUB of a whole long novel. The library over `/wns` is of type Book.

- **Folder Watching is on** (Settings → General; it was off until 2026-10-31). New files are picked up within minutes without a manual scan: Tanya showed up under "Recently updated" on 2026-10-31. Per-library overrides were never touched.
- **Lucky★Star's CBZs had a blank first page**, so every cover was white. The page was removed from each CBZ on 2026-11-15 ([2026-11-15](../incidents/2026-11-15-kavita-white-volume-covers.md)).
- **Uploads from a phone** go through [Nextcloud](nextcloud.md)'s external storage (`/mnt/manga`), which needed write access for Nextcloud's uid 33 on the manga folder.
- **Series from chapter folders of images** are packed on the laptop by [`tools/make-cbz.py`](../../tools/make-cbz.py) (linked as `~/.local/bin/make-cbz`): one CBZ per volume, one per chapter not yet in a volume, each with a `ComicInfo.xml`, from a `series.toml` in the source folder. It writes to `./<folder>/` and prints the `rsync` to `media/manga/<folder>/`. An image in the source folder's `covers/`, named by volume number (`v01.jpg`), is packed into that volume as `!cover.<ext>`: Kavita takes the first image whose name matches `cover` or `folder` as the cover, else the first image in natural order, and still shows it as a page, so it is page 1 (Kavita `develop`, `Kavita.Services/ArchiveService.cs` `FindCoverImageFilename`, `Scanner/Parser.cs` `CoverImageRegex`, read 2026-11-13; unverified on the server). Kavita reads `<Series> v01` and `<Series> c001` file names, and a chapter number with only one decimal digit. ComicInfo `Series` overrides the file name, so `series` must be the name Kavita already shows for that series. `Count` (set only for completed series) marks the series Completed when it equals the highest volume. Source: Kavita `develop` at `9e17770`, read 2026-11-02 (`Kavita.Services/Scanner/Parser.cs`, `ProcessSeries.cs`). Verified 2026-11-02: My Girl, packed and rsynced this way, showed in Kavita with its volumes and metadata.
- **The tools also run on homelab** (since 2026-11-13): `make-cbz.py` and `epub-drop-sets.py` (since 2026-11-23) are copied to `~/tools/` with `rsync -t` (not a git checkout, so copy them again after a change) and linked into `~/.local/bin`.
  - **Packing on the server:** run make-cbz from the library folder, so it writes the CBZs straight into it: `cd /mnt/hdd-4tb/media/manga && make-cbz <chapter folder>`. Then run `chmod -R u=rwX,g=rwX,o=rX "<series folder>"` so the permissions match the laptop's `rsync --chmod=D775,F664`, which keeps Nextcloud's uploads able to write into the folder. The `rsync` line make-cbz prints at the end is meant for the laptop; on the server it would copy the folder onto itself. Verified 2026-11-14: *Kubera* (no `[volumes]`) packed into 742 one-chapter CBZs (c000–c740 and c032.5, 2.5 GB) in `media/manga/Kubera/`, and Folder Watching queued `ScanFolder for /manga/Kubera` right away.
- Layout: one folder per series, volumes as CBZ (manga, light novels) or EPUB (web novels, classics). The manga and light-novel libraries are of type Manga, pointed at `/manga` and `/lns`. The classics library is of type Book, pointed at `/books`, and the web-novel library is of type Book, pointed at `/wns`.
- **A series must live in exactly one folder.** Kavita takes the series name from the file names, so two folders whose files parse to the same series become one series bound to one folder. Each scan drops the other folder's volumes, and the log says `Volume cleanup code was trying to remove a volume with a file still existing on disk`. Merge the files into one folder ([2026-11-01](../incidents/2026-11-01-kavita-series-split-across-two-folders.md)).
- `media/manga`, `media/lns` and `media/wns` (since 2026-11-13) are in the nightly [backup](restic.md). `media/books` is not, since public-domain EPUBs can be downloaded again.
- Uptime Kuma checks `http://localhost:5000/api/health`.
- **Reading profiles** (`kavita_admin`, verified 2026-11-23 and, for LN profile, 2026-11-27, Kavita 0.9.1.4, follow-up 67 done). **Webtoon** (Reader mode Webtoon, no device binding) is bound to Nichijou, Kubera, Is the Order a Rabbit, Gintama and Feng Shen Ji. **Manga Reading profile** (two-page spreads right to left, no page splitting) is bound to Hakumei & Mikochi, on Firefox on Linux and Firefox on Windows (devices 1 and 7) only, since spreads need a wide screen. Other devices get Default for it. **LN profile** (book reader: font 150 since 2026-11-27, margin 5, Paper theme, Tap to paginate) is bound to the **LN library** (since 2026-11-27), on every device (no device list), so light novels added later get it too. Until then it was bound to 6 series and applied on the iPhone only, so the other 12 light novels and every desktop browser got Default ([2026-11-27](../incidents/2026-11-27-kavita-ln-profile-skipped-on-windows.md)). Its old series bindings (Spider, Oregairu, Rascal, Torture Princess, Tanya, Ascendance of a Bookworm Part 1) are still there and harmless. Spider and Oregairu keep Implicit profiles on Linux with desktop font and margins, which outrank it there on purpose. No other profile is bound to a library. The **Default Profile** is single page, right to left, and Monthly Girls' Nozaki-kun uses it on purpose. Devices: 1 Firefox on Linux, 3 Komic on iPhone (the Komic app), 7 Firefox on Windows, 8 Safari on iPhone. 2, 4, 5 and 6 are deleted. A few bindings and Implicit profiles still point at deleted series (45, 159, 11, 16, 166) or at deleted device 2. They're harmless and the UI can't clear them. They're stored in `kavita.db` table `AppUserReadingProfiles`, with `SeriesIds`, `LibraryIds` and `DeviceIds` as JSON lists. `Kind` is 0 for Default, 1 for a User's own profile and 2 for Implicit. `ReaderMode` is 0 for Left-Right, 1 for Up-Down and 2 for Webtoon. Devices are in `ClientDevice`.

## Known issues

- **An EPUB's last collection becomes its series.** Kavita takes the last `belongs-to-collection` as the series and the last `group-position` as the volume, and ignores `collection-type` (`Kavita.Services/BookService.cs` `ParseInfo`, `develop`, read 2026-11-23). Standard Ebooks lists reading lists (`set`) after the series, so its books land under a list's name. Books with the same list position collapse into one book: 8 Sherlock Holmes books showed as one ([2026-11-23](../incidents/2026-11-23-kavita-classics-filed-under-reading-lists.md)). `epub-drop-sets` fixes the files.
- **A white cover means a blank first page.** Kavita uses the first image named `cover` or `folder`, else the first image in natural order. Some files put a blank page first (Lucky★Star had `000.jpg` before the real `0000.jpg`). Check the first images in the archive before blaming Kavita. Remove the page in a new copy rather than in place ([2026-11-15](../incidents/2026-11-15-kavita-white-volume-covers.md)). The other suspect folders, Ctrl Alt Resign and Angel Densetsu, turned out fine (follow-up 50, done 2026-12-12): their small images are title pages or come after the real cover.
- **A series ignores its reading profile.** The reader takes, in order: an Implicit profile for the series, the series' profile, the library's profile, then Default. A profile with a device list is skipped on any device not in it (`Kavita.Database/Repositories/AppUserReadingProfileRepository.cs` `GetProfileForSeries`, `develop`, read 2026-11-23). Runbook: [A Kavita series opens with the wrong reader settings](../runbooks/kavita-reading-profile-not-applied.md). The traps:
  - A profile bound series by series misses every series added later. To cover a library, bind the profile to the library ([2026-11-27](../incidents/2026-11-27-kavita-ln-profile-skipped-on-windows.md)).
  - Changing a setting inside the reader creates a hidden Implicit profile for that series and device, which then wins. Use the reader's "update parent profile", or ⋯ → Clear Reading Profile on the series and set the profile again. Clear removes the series' Implicit profiles on every device and unbinds it from every profile. Set Reading Profile removes only the Implicit profiles on that profile's own devices, so on a profile with no device list it removes none (`Kavita.Services/Reading/ReadingProfileService.cs`, `v0.9.1.4`, read 2026-11-23).
  - A browser whose site data is reset comes back as a new device with the same name ("Firefox on Windows" twice), which isn't in the old device lists. Leave a profile's device list empty unless it really differs per device ([2026-11-23](../incidents/2026-11-23-kavita-reading-profile-not-applied.md)).
  - **Deleting a device is permanent.** Settings → Device Manager → Client Devices → Delete only marks it inactive, but Kavita never matches a returning client to an inactive device. That client comes back as a new device, outside every device list that named the old one. The cards show no ids, and two can share a name, so tell them apart by Last Seen (shown in local time) before deleting ([2026-11-23](../incidents/2026-11-23-kavita-iphone-device-deleted.md)).
- **Browsers keep old covers.** After a cover changes, a browser that showed the old one keeps showing it. A scan shows the new cover until the page is reloaded. A private window shows what the server has. Clearing the site's data in that browser fixes it.

## Runbooks

- [Media libraries are empty, or nothing runs, after a reboot](../runbooks/media-libraries-empty-after-reboot.md)
- [Kavita shows fewer books or volumes than are on disk](../runbooks/kavita-missing-volumes.md)
- [A Kavita series opens with the wrong reader settings](../runbooks/kavita-reading-profile-not-applied.md)

## Incidents

- [2026-10-02: media libraries empty after the HDD mounted late](../incidents/2026-10-02-media-libraries-empty-after-late-hdd-mount.md)
- [2026-10-30: slow to open manga under heavy traffic (server's Wi-Fi downlink at 7.3 Mbit/s)](../incidents/2026-10-30-server-wifi-downlink-stuck-at-mcs0.md)
- [2026-11-01: only the last volume showed, because the series was split across two folders](../incidents/2026-11-01-kavita-series-split-across-two-folders.md)
- [2026-11-15: white cover on every Lucky★Star volume (a blank first page in each CBZ)](../incidents/2026-11-15-kavita-white-volume-covers.md)
- [2026-11-23: classic novels filed under reading-list names, one Sherlock Holmes book shown for eight](../incidents/2026-11-23-kavita-classics-filed-under-reading-lists.md)
- [2026-11-23: series opened in paged mode although bound to the Webtoon profile (a device binding that missed the browser, and hidden Implicit profiles)](../incidents/2026-11-23-kavita-reading-profile-not-applied.md)
- [2026-11-23: the iPhone's device entry deleted by mistake while removing stale devices (it came back as a new device, outside LN profile's device list)](../incidents/2026-11-23-kavita-iphone-device-deleted.md)
- [2026-11-27: Ascendance of a Bookworm on a Dark page on Windows (LN profile applied on the iPhone only, and 12 of 18 light novels never bound)](../incidents/2026-11-27-kavita-ln-profile-skipped-on-windows.md)
