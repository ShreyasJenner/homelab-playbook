# Nextcloud can't open, create, move or delete files

## Symptom

- "Creating new folder failed", or "you don't have access to this resource" (403) in the web UI or the desktop client.
- Files can be read but not moved or deleted.
- Moving into an external folder fails with "Move or Copy: failed on some elements".
- **An external folder won't open:** clicking it in the web UI does nothing, and the iOS app opens it but shows nothing inside, though the files are on the host. Its sibling folders open.
- The Nextcloud log shows `Sabre\DAV\Exception\Forbidden`, `mkdir(): Read-only file system` or "permission denied".

It usually happens in an external storage folder or after an import.

## Check

**0. For a folder that won't open: can uid 33 list it?** This test only reads.

```bash
sudo docker exec -u www-data nextcloud_app php -r '$r=scandir("<container path>"); var_dump($r===false ? false : count($r)); var_dump(error_get_last());'
find <host path> \( -type d ! -perm -o=rx -o -type f ! -perm -o=r \) -printf '%M %u:%g %p\n' | head
```

**Before a write: can uid 33 write to the destination?** This test only reads.

```bash
sudo docker exec -u www-data nextcloud_app php -r 'foreach (["<container path>","<container path>/<subfolder>"] as $p) { echo $p, " ", var_export(is_writable($p), true), "\n"; }'
```

**1. Ask PHP directly.** It prints the real reason:

```bash
sudo docker exec -u www-data nextcloud_app php -r "var_dump(mkdir('<container path>/t')); var_dump(error_get_last());"
sudo docker exec -u www-data nextcloud_app rmdir '<container path>/t'   # clean up if it worked
```

**2. Is the mount read-only?**

```bash
sudo docker inspect --format '{{range .Mounts}}{{.Source}} -> {{.Destination}} rw={{.RW}}{{"\n"}}{{end}}' nextcloud_app
findmnt /mnt/hdd-4tb          # the host disk itself mounted ro?
```

**3. Who owns it, and can uid 33 write to it?** Nextcloud runs as `www-data`, uid 33. Moving or deleting needs write access on the **parent folder**, not just the file.

```bash
stat -c '%U:%G (%u:%g) %A %n' <host path> <host path>/..
getfacl -p <host path> 2>/dev/null | head
```

**4. Nextcloud's own settings.** Is the external storage marked read-only, or not shared with that user? (Admin settings → External storage.) Is the share itself read-only?

## Likely causes

1. **The volume is mounted read-only** (`:ro` in compose), or the host disk went read-only.
2. **uid 33 has no write permission** on the folder or its parent. The host folders belong to `alice` (uid 1000).
3. **Files imported with `docker cp` are owned by root or 1000**, not `www-data`.
4. **A Nextcloud setting**: the external storage is read-only, or the share has no edit permission.
5. **uid 33 can't read the folder** (the folder won't open). The folder is mode `700` (`drwx------`), as `games/setups` was, probably from a copy or extraction that kept the original mode. Nextcloud sees the name in the parent, but `scandir` returns `Permission denied`. Check 0 tells it apart from a stale cache: if PHP can list the folder, permissions aren't the cause.
6. **The file is already being deleted.** A big file on the 4 TB disk is copied to the trash first, and a second delete meanwhile gives a red error (`DELETE 423` in `sudo docker logs nextcloud_app`). The copy shows up, growing, in `~/docker/nextcloud/data/data/<user>/files_trashbin/files/`.

## Fix

- **Cause 1:** remove `:ro` from the volume in `~/docker/nextcloud/docker-compose.yml`, then `sudo docker compose up -d` (not `restart`).
- **Cause 2:** give uid 33 write access on the destination folder. The two options:
  ```bash
  sudo chmod -R o+rwX <host path>                     # simplest; anyone on the host can write
  # or a shared group:
  sudo chgrp -R www-data <host path>
  sudo chmod -R g+rwX <host path>
  sudo find <host path> -type d -exec chmod g+s {} +  # new files inherit the group
  ```
  - **`o+w` is what the external folders here use.** `manga`, `lns`, `backup/vns` and, since 2026-12-06, `games` are `drwxrwxrwx` at the top (verified 2026-12-06).
  - **The folders' own group doesn't help.** They belong to group `alice` (1000), and `www-data` isn't in it.
  - **Skip `-R` where another service writes below.** In `media/games`, `o+w` went on `games` itself and, with `find setups -type d -exec chmod o+w {} +`, on the folders inside `setups`. That keeps `saves` read-only, because Syncthing writes there.
  - ACLs (`setfacl -R -m u:33:rwx` plus a default ACL `-d -m u:33:rwx`) would be tidier, but the `acl` package isn't installed (2026-12-06).
  - Don't `chown -R 33:33` a folder you also use from the host or another container.
- **Cause 3:** `sudo docker exec nextcloud_app chown -R www-data:www-data /var/www/html/data/<user>/files/`
- **Cause 5:** `chmod -R o+rX <host path>`, run as `alice` (the owner), then `files:scan` on that path. Save the old modes first, then use them to undo:
  ```bash
  find <host path> -printf '%m\t%p\n' > ~/<name>.bak-YYYYMMDD
  # undo:
  while IFS=$'\t' read -r m p; do chmod "$m" "$p"; done < ~/<name>.bak-YYYYMMDD
  ```
- **Cause 6:** wait for the first delete to finish. Don't clear the locks or restart the container.
- Afterwards, `sudo docker exec -u www-data nextcloud_app php occ files:scan --path="/<user>/files"` (or `--all`).

Rootless Docker won't fix this. It remaps uids and makes it worse.

## Verify

The PHP `mkdir` test returns `bool(true)` (`is_writable` returns `true`), or the `scandir` test returns a count, and the action works in the client.

## Related incidents

- [2026-08-23: external storage folder was read-only](../incidents/2026-08-23-nextcloud-external-storage-read-only.md)
- [2026-09-02: couldn't create folders in new external storage](../incidents/2026-09-02-nextcloud-external-storage-permission-denied.md)
- [2026-09-30: couldn't move or delete files in external storage](../incidents/2026-09-30-nextcloud-cant-move-or-delete-files.md)
- [2026-10-06: imported files had the wrong owner](../incidents/2026-10-06-nextcloud-files-imported-with-wrong-owner.md)
- [2026-12-06: Games/setups wouldn't open, and nothing could be moved into Games](../incidents/2026-12-06-nextcloud-games-setups-unreadable.md)
- [2026-12-13: a delete that looked stuck](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md#found-on-the-way-a-delete-that-looked-stuck) (cause 6)
