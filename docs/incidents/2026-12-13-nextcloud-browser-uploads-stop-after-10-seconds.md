# Big browser uploads to Nextcloud stopped by themselves after 10 seconds

- **Date:** 2026-12-13 (happening now and then since Nextcloud was set up)
- **Status:** resolved
- **Service:** [Nextcloud](../services/nextcloud.md) 35.0.3, web UI
- **Runbook:** [A big browser upload to Nextcloud stops by itself](../runbooks/nextcloud-browser-upload-stops.md)
- **Source:** verified on homelab, 2026-12-13 (`~/nc-upload-1.txt` to `~/nc-upload-7.txt`, `~/nc-delete-1.txt`, `~/nc-delete-2.txt`), plus two recordings of the browser's console

## Symptom

Sometimes a large upload in the web UI stopped and the file never appeared, so it had to be uploaded again. It happened in every browser and on every device. It seemed to happen when another folder was clicked. Example: `sweet-pool.zip` (2.67 GB) into `VNs`, 09:51:16 to 09:51:26 UTC.

## Cause

**Apache's `mod_reqtimeout` drops a request whose body doesn't start arriving within 10 seconds.** The `nextcloud:35` image has it on, with Debian's default `body=10,minrate=500`. Nextcloud's docs [warn about it](https://docs.nextcloud.com/server/stable/admin_manual/configuration_files/big_file_upload_configuration.html).

The web UI sends a big file as 100 MB chunks, 5 at a time. Each took about 7 seconds. It depends on how the five requests reach Apache:

| Upload (UTC) | How the chunks arrived | Result |
|---|---|---|
| 10:22:12 | all 5 in the same second | chunk 1 `201`, the other four `400`, stopped at 10:22:22 |
| 10:22:51 | mostly one at a time, about 7 s apart | 28 of 28, finished |

When all five are open at once, the last ones wait more than 10 seconds for their turn. Apache cuts them off, and Nextcloud logs `Expected filesize of 104857600 bytes but read … 0 bytes`. The upload library then cancels the whole file and deletes its chunks. Why the requests sometimes arrive together and sometimes don't isn't known.

**The proof:** a request to `localhost:8080` whose body never came was answered after exactly 10 s before the fix. After it, there was no answer within 25 s.

## Did it leave anything on the disk?

- **A single big file: no.** The browser deletes the chunks (`DELETE … 204`). Both accounts' `uploads/` folders were empty, and there were no `.part` files.
- **A folder: yes.** Small files go straight to their destination, so the finished ones stay. A `RimWorld` test upload cancelled with the X left 75 files (382 MB) and up to 621 folders, and went on creating folders for 10 seconds after the cancel. It was deleted the same day.

## Ruled out

- **Changing folders:** one recording shows an upload stopping with no click at all. In the next, `misc` was opened 15 seconds in and the upload carried on. For Sweet Pool, `misc` opened 20 seconds *after* the stop.
- **The page reloading:** no page request in the access log, and the 30-second notification poll kept its rhythm.
- **The file landing in another folder** ([nextcloud/server#58352](https://github.com/nextcloud/server/issues/58352)): there was only one copy. That bug is real for folder uploads, and 35.0.4 fixes it (follow-up 122).
- **A click on the X ("Cancel uploads"):** the recording shows none. It leaves the same trace in the access log as a failed chunk, which was misleading for a while.
- **Disk space:** 311 GB free on `/` and 1.3 TB on the 4 TB disk.

## Fix

`~/docker/nextcloud/apache-reqtimeout.conf` is mounted into the container as `/etc/apache2/conf-enabled/zz-reqtimeout.conf`:

```
RequestReadTimeout header=20-40,MinRate=500 body=0
```

It removes the limit on request bodies only. The limit on headers stays, and so does Apache's general `Timeout 300`. The container was recreated on the same image. **Check:** the first upload after the fix had all 5 chunks arrive together, the case that failed before, and finished 28 of 28.

**Undo:** `cd ~/docker/nextcloud && cp -p docker-compose.yml.bak-20261213 docker-compose.yml && sudo docker compose up -d --no-deps app`

## Found on the way: a delete that looked stuck

Deleting a 2.86 GB test file from `VNs` gave a red error, and a second one seemed to hang. Neither was broken:

- A delete moves the file to the trash, which is on the NVMe. From the 4 TB disk that's a full copy.
- The first delete competed with an upload to the same disk, then with the second delete. The two copies together managed about 7 MB/s, and the first took more than 10 minutes. Idle, the disk reads at 76 MB/s.
- The red error was a second delete request, 19 seconds after the first. Nextcloud refused it (`423 Locked`) because the first still held the lock.

Both finished by themselves, and no locks were left.
