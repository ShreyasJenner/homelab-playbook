# Lucky★Star showed a white cover for every volume

- **Date:** 2026-11-15
- **Status:** resolved
- **Service:** Kavita (manga)
- **Runbook:** none (first occurrence)
- **Source:** verified on homelab, 2026-11-15 (`~/kavita-cover-{1..3}.txt`).

## Symptom

Every volume of *Lucky★Star* (`media/manga/Lucky★Star/`, 8 CBZs) had a white cover in Kavita, and page 1 in the reader was white too. It had been like that since the series was added (user).

## Cause

Each CBZ starts with a blank page `000.jpg`, and the real cover comes after it as `0000.jpg`. The blank page is the same file in every volume: `12804 B, crc e625354e` in v01–v03 and `16901 B, crc 93c5b347` in v04–v08. The real covers are 3.8–6.9 MB. No image's name contains `cover` or `folder`, so Kavita took the first image in natural order. `000` and `0000` are both 0, and the blank page comes first.

After the fix, the phone browser kept showing white covers for v01–v04. A scan of the series showed the new covers until the page was left and opened again. The server had the right covers, so the phone browser had cached the old images. v05–v08 were probably never loaded on that phone before the fix, so they weren't cached. A private window showed all 8 covers correctly.

## Ruled out

- **A transparent PNG drawn as white:** every first image is a JPEG.
- **A `cover`- or `folder`-named image that Kavita prefers:** none in any volume.
- **Only Kavita's cover cache:** the reader showed the white page too, and it was in the archives.
- **Kavita's stored covers still white after the fix** (read-only query of `kavita.db`): each volume has one chapter row, with the new page counts (157, 157, 156, 152, 139, 147, 155, 142). The volume and its chapter use the same cover file (`v<volume>_c<chapter>.png`). The files are 262–320 KB, written at 14:09 that day, and none is locked.

## Fix

The 8 CBZs in `media/manga` were fixed in new copies, not in place. A Python `zipfile` script wrote a copy of each archive without the blank `000.jpg`. It dropped only that name with one of the two CRCs, tested the new archive, and renamed it over the media file. Afterwards:

- Each file now starts with `0000.jpg` and has one image fewer.



Folder Watching rescanned the series. The cover files were regenerated at 14:09, and a private window showed all 8 covers. On the phone, clearing the site data for `manga.example.com` in its browser removes the cached white covers (user to confirm).

## Left over

- A library-wide check found other folders whose first image is under 25 KB in 2 or more CBZs: Kubera (8 files), Ctrl Alt Resign (3) and Angel Densetsu (2). Follow-up 50 (done 2026-12-12) found nothing to fix: no blank page repeats in Ctrl Alt Resign, Angel Densetsu's small images come after its real covers, and Kavita shows proper covers for both. Kubera's weren't looked at again.
