# Kavita opened Ascendance of a Bookworm on a Dark page although it was bound to LN profile

- **Date:** 2026-11-27
- **Status:** resolved
- **Service:** [Kavita](../services/kavita.md) (`kavita_admin` account, Kavita 0.9.1.4)
- **Runbook:** [A Kavita series opens with the wrong reader settings](../runbooks/kavita-reading-profile-not-applied.md)
- **Source:** verified on homelab, 2026-11-27 (`~/kavita-bookworm-{1,2,3}.txt`, read-only queries of `kavita.db` and the Kavita log).

## Symptom

*Ascendance of a Bookworm: Part 1 Daughter of a Soldier* opened in Firefox on Windows on a black page with a small font, instead of LN profile's Paper theme and larger font. It was the first time the user read it in Kavita. Other light novels were wrong on that browser too. The user had assumed LN profile was set for every light novel.

## Cause

1. **LN profile applied on the iPhone only.** Its device list was `[8]` (Safari on iPhone), as set up on 2026-11-23. The browser in use was device 7, `Firefox on Windows`, last seen at 00:42 UTC on 2026-11-28 (16:42 local, 2026-11-27). Kavita skipped LN profile there and used the Default profile: `BookThemeName=Dark`, `BookReaderFontSize=100`, `BookReaderMargin=15`. That's the black page and the small font. The log shows the same for Tanya, which was bound (`GET /api/reading-profile/2/174` at 16:51).
2. **Most light novels were never bound.** Only 6 of the 18 series in the LN library were bound to LN profile: Spider, Oregairu, Rascal, Torture Princess, Tanya, and Bookworm Part 1, which the user bound today (`POST /api/reading-profile/series/86` at 16:48:09). The profile had no library binding (`LibraryIds []`). So the other 12 series got Default on every device, the iPhone included: the other eight Bookworm series (Parts 2–5, Official Fanbook, Short Story Collection, Royal Academy Stories - First Year, Hannelore's Fifth Year), Konosuba, Re:ZERO, Spice and Wolf and The Apothecary Diaries. Light novels added later would have started on Default too.

LN profile's font was 150, not the 120 recorded on 2026-11-23: the user had raised it while testing (`POST /api/reading-profile` at 16:47:47).

## Ruled out

All from `~/kavita-bookworm-1.txt`:

- **Bookworm not bound:** Part 1 (series 86) was in LN profile's `SeriesIds` (cause 2 applies to the other 12 series, not to Part 1).
- **A hidden Implicit profile on Bookworm:** no `Kind 2` row named any of the nine Bookworm series.
- **Not an EPUB, so a different reader:** all nine Bookworm series are `Format 3` (EPUB) in library `LN` (type 4).
- **Another account:** the user was signed in as `kavita_admin`, which owns LN profile.

## Fix

1. Online SQLite backup: `~/docker/kavita/config/kavita.db.bak-20261127` (16:54, `integrity: ok`). Deleted the same day once the test passed, at the user's request (`~/kavita-bookworm-4.txt`, after an integrity check of the live database).
2. Settings → Reading Profiles → LN profile: every device unticked, font set back to 120.
3. LN library's ⋯ in the sidebar → Set Reading Profile → LN profile.

Check (`~/kavita-bookworm-3.txt`): `LN profile: libraries [2] | devices [] | font 120 | margin 5 | theme Paper | tap 1`. The Implicit profiles left on LN series either sit on deleted device 2 (24, 28, 30, 31, 40), so they never apply, or are the Linux desktop settings kept on purpose for Spider and Oregairu (25, 27). Then Bookworm Part 1, which is bound by series, and Part 2, which gets the profile only through the library, both opened in Firefox on Windows with LN profile's settings (user, 2026-11-27).

After the test the user set LN profile's font to 150 on purpose. The database showed `('[2]', '[]', 150)` (LibraryIds, DeviceIds, font) at about 17:05 (`~/kavita-bookworm-4.txt`).

Undo: tick device 8 on LN profile again and clear the LN library's profile (library ⋯ → Clear Reading Profile). The 2026-11-27 backup is gone. The only database backup left is `kavita.db.bak-20261123`, which predates follow-up 67 and would revert it too.

## Lesson

To cover a whole library, bind the profile to the library, not series by series. Leave the device list empty unless the settings really differ per device.
