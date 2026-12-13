# Nextcloud desktop on the Surface couldn't sync folder names containing "?"

- **Date:** 2026-11-22
- **Status:** resolved (workaround: the Surface's client was switched to classic sync and those folders aren't synced)
- **Service:** [Nextcloud](../services/nextcloud.md) (desktop client on the Surface's Windows)
- **Runbook:** none (one-off)

## Symptom

The tray of Nextcloud Desktop 35.0.3 on the Surface (`laptop-3`, account `bob`, virtual files) kept showing a sync error on every run:

> `LNs/So I'm a Spider, So What?`: Folder names containing the character "?" are not supported on this file system.

The client log (`%APPDATA%\Nextcloud\logs`) recorded it as `SyncFileItem::FileNameInvalid`. The same log also had a local delete of `Games` at 22:35.

## Cause

Windows doesn't allow `\ : * ? " < > |` in file names. Two series in the Kavita libraries have a `?` in their names. One is the folder `media/lns/So I'm a Spider, So What?`. The other is `media/manga/That Girl Is Cute... But Dangerous?`, the folder and all its `.cbz` files. A `find` for those characters across `lns`, `manga` and `games` found 24 entries, all in these two series.

## Ruled out

- **The `Games` delete:** the user had deleted the folder by accident and restored it.
- **Hiding the two folders with the client's ignore list** (`%APPDATA%\Nextcloud\sync-exclude.lst`): tried, and the error stayed after a client restart, even though the log showed `Adding user defined ignore list to csync`. On Windows, csync's built-in character check (`_csync_excluded_common` in `src/csync/csync_exclude.cpp`) returns `CSYNC_FILE_EXCLUDE_INVALID_CHAR` before the user's patterns are checked (nextcloud/desktop `master`, read 2026-11-22). No ignore pattern can hide a `?` name on Windows. The list was put back from its backup.
- **The `terms_of_service` and `login/v2/poll` 404s:** noise. That app isn't installed, and the login poll had finished.

## Fix

The user chose to keep the server names as they are. Renaming would change the names Kavita parses series from, and could split the series or lose reading progress. The Surface's client was moved from virtual files to classic sync with selective sync instead:

1. In the client, the folder sync connection was removed (the account stays). No file had been downloaded under virtual files, so nothing local was lost.
2. `C:\Users\alice\Nextcloud` was renamed to `C:\Users\alice\Nextcloud.old-vfs-20261122` (empty placeholders only), and an empty folder was created in its place. The old folder was deleted on 2026-12-12.
3. The connection was added again at `/` with virtual files off, and `Games`, `LNs`, `Manga` and `VNs` unticked.

Check: `nextcloud.cfg` has `virtualFilesMode=off`, the journal's selective-sync list is exactly `Games/`, `LNs/`, `Manga/` and `VNs/`, and Documents, Photos, Videos and VN Save Data are local (633 MB in total). The log has 0 `FileNameInvalid` entries and no network errors across 9,695 lines after the re-add. C: has 42.5 GB free.

Undo: remove the connection, then add it again with "Use virtual files" on. The old folder can be deleted once the new setup has proved itself.
