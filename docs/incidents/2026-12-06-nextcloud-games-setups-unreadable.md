# Games/setups wouldn't open in Nextcloud, and nothing could be moved into Games

- **Date:** 2026-12-06
- **Status:** resolved
- **Service:** [Nextcloud](../services/nextcloud.md) (external storage `/Games`, account `Shreyas`)
- **Runbook:** [Nextcloud can't open, create, move or delete files](../runbooks/nextcloud-cant-write-files.md)
- **Source:** verified on homelab, 2026-12-06 (`~/nc-games-{1..5}.txt`).

## Symptom

1. In the web UI, clicking `Games/setups` did nothing. The iOS app opened `setups` but showed it as empty. `Games/saves` opened normally, and the installers were present on the host.
2. Once `setups` opened, moving a file from `Misc` (in the user's own files) into `Games` was refused. Moving a zip into `Games/setups` failed with "Move or Copy: failed on some elements".

## Cause

Both problems came from host permissions for `www-data` (uid 33), which Nextcloud runs as:

1. **`setups` was `drwx------ alice:alice`**, and so was `setups/3d`. uid 33 couldn't list it: `scandir(/mnt/games/setups): Failed to open directory: Permission denied`. Nextcloud could see the folder's name in `Games`, so the iOS app showed `setups` as an empty folder. Both folders date from 2026-09-16. How they got mode `700` isn't known; it was probably a copy or extraction that kept the original mode. The size of `setups` played no part.
2. **uid 33 can't write to `Games` (`media/games`, `drwxrwxr-x`) or to `setups`.** The `is_writable` check printed `false` for both. The other writable external folders (`manga`, `lns`, `backup/vns`) are all `drwxrwxrwx` at the top: `o+w` is what gives Nextcloud write access here. `www-data` isn't in group 1000, so the folders' `alice` group gives Nextcloud nothing.

## Ruled out

- **Names Nextcloud can't handle in `setups`:** no names that aren't valid UTF-8, and no control characters or backslashes (`~/nc-games-1.txt`).
- **Symlinks in `setups`** pointing outside the mount: none found.
- **A stale file cache or lock:** not needed to explain the symptom. The PHP test failed on the disk itself.
- **The source side of the move:** `Misc` is `www-data:www-data drwxr-xr-x` in `data/Shreyas/files`, so Nextcloud could delete from it.
- **A Nextcloud setting:** the `/Games` mount has `readonly: ""`. `Misc` isn't a share.

## Fix

All of the following was done as `alice`, the owner of the folders, so no `sudo` was needed:

1. `chmod -R o+rX media/games/setups`: "others" can read every file and enter every folder. `setups` is now `drwx---r-x`. Then `occ files:scan --path="/Shreyas/files/Games/setups"`: 22 folders, 110 files, 0 errors. The old modes are in `~/nc-games-setups-modes.bak-20261206` (132 entries).
2. `chmod o+w media/games`, on that folder only: `775` → `777`. The old mode is in `~/nc-games-mode.bak-20261206`.
3. `find media/games/setups -type d -exec chmod o+w {} +`: write access on `setups` and every folder inside it, so things can also be moved within it. The old modes are in `~/nc-games-setups-dirmodes.bak-20261206` (22 folders).

`saves` was left as it was (`drwxr-xr-x`, read-only for Nextcloud): Syncthing writes to `saves/ludusavi`, and the [Syncthing page](../services/syncthing.md) says Nextcloud mustn't become a third writer there.

Check: `is_writable` prints `true` for `/mnt/games`, `/mnt/games/setups` and `/mnt/games/setups/3d`, and `false` for `/mnt/games/saves`. `setups` opens in the web UI and the iOS app, and a zip moved from `Misc` into `Games/setups` arrived.

Undo:
```bash
chmod 775 /mnt/hdd-4tb/media/games
while IFS=$'\t' read -r m p; do chmod "$m" "$p"; done < ~/nc-games-setups-dirmodes.bak-20261206
while IFS=$'\t' read -r m p; do chmod "$m" "$p"; done < ~/nc-games-setups-modes.bak-20261206   # back to 700 as well
```

Anything moved in through Nextcloud now belongs to `www-data`. From the host, `alice` can delete it, but can't change it, or delete anything inside a folder Nextcloud created, without `sudo`.

Follow-up 107 (done 2026-12-07) checked every external folder for anything Nextcloud can't read, by running `find` as `www-data` inside `nextcloud_app`. It found nothing, so `setups` was the only case.
