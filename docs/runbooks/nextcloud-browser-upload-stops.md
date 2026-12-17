# A big browser upload to Nextcloud stops by itself

## Symptom

A large file uploaded in the web UI stops partway and never shows up in its folder. It works on another try. The Nextcloud log has `Expected filesize of 104857600 bytes but read (from Nextcloud client) and wrote … bytes`.

## Check

**1. How did each upload end?** One line per big upload. The log starts when the container was last recreated.

```bash
mkdir -p ~/paste-out; {
sudo docker logs nextcloud_app 2>/dev/null | awk '
$7 ~ /^\/remote.php\/dav\/uploads\/.*web-file-upload-/ {
  split($7, a, "/"); id = substr(a[6], 17, 8); m = substr($6, 2); t = substr($4, 14)
  split(t, h, ":"); s = h[1] * 3600 + h[2] * 60 + h[3]
  if (!(id in first)) { first[id] = t; s0[id] = s; order[++n] = id }
  last[id] = t
  if (m == "PUT") { if ($9 ~ /^2/) ok[id]++; else bad[id] = bad[id] " " $9; if (s - s0[id] <= 2) tog[id]++ }
  if (m == "MOVE") mv[id] = $9
  if (m == "DELETE") del[id] = $9
}
END { for (i = 1; i <= n; i++) { d = order[i]; printf "%s -> %s %s  ok=%d bad=[%s] started_together=%d  %s\n", first[d], last[d], d, ok[d], bad[d], tog[d], (mv[d] ~ /^2/ ? "FINISHED" : (del[d] ? "STOPPED" : "unfinished")) } }'
} 2>&1 | tee ~/paste-out/nc-upload-check.txt
```

`STOPPED` about 10 seconds after the start, with several `400`s, points to cause 1. A click on the X also shows as `STOPPED` with `400`s, but at any time.

**2. Does Apache cut off a slow body?** This sends a request whose body never comes.

```bash
mkdir -p ~/paste-out; {
sudo docker exec nextcloud_app cat /etc/apache2/conf-enabled/zz-reqtimeout.conf
if exec 3<>/dev/tcp/127.0.0.1/8080; then
  printf 'POST /status.php HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/octet-stream\r\nContent-Length: 1000\r\nConnection: close\r\n\r\n' >&3
  SECONDS=0; r=; read -r -t 25 r <&3; echo "answer after ${SECONDS}s: ${r:-none within 25s}"
  exec 3>&-
fi
} 2>&1 | tee ~/paste-out/nc-upload-timeout.txt
```

`none within 25s` is right. An answer after 10 s means the limit is back.

**3. Did it leave anything on the disk?**

```bash
mkdir -p ~/paste-out; {
sudo docker exec nextcloud_app sh -c 'du -sh /var/www/html/data/*/uploads'
sudo docker exec nextcloud_app find /var/www/html/data /mnt -path '*/appdata_*' -prune -o -type f -name '*.ocTransferId*.part' -printf '%s bytes %p\n'
} 2>&1 | tee ~/paste-out/nc-upload-leftovers.txt
```

`4.0K` per account and no `.part` files means nothing is left. A cancelled **folder** upload does keep its finished files, in the destination folder itself.

## Likely causes

1. **Apache's `mod_reqtimeout`**: the body limit (10 seconds by default) is back, because `apache-reqtimeout.conf` isn't mounted.
2. **The X ("Cancel uploads")** next to the progress bar was clicked.
3. **The tab was reloaded or closed.** Opening another folder in the same tab is fine.
4. **A very slow connection.** A chunk that waits more than 300 seconds would hit Apache's general `Timeout`. Not seen so far.

## Fix

- **Cause 1:** check that `~/docker/nextcloud/apache-reqtimeout.conf` has `RequestReadTimeout header=20-40,MinRate=500 body=0`, and that the `app` service mounts it at `/etc/apache2/conf-enabled/zz-reqtimeout.conf:ro`. Then run `sudo docker compose up -d --no-deps app` in that folder, and check 2 again.
- **Causes 2 and 3:** upload the file again.
- **Leftover chunks:** Nextcloud's background jobs remove them after a day, as long as they run ([Background jobs](../services/nextcloud.md#background-jobs)).
- **A half-uploaded folder:** wait until it stops growing, then delete it in Nextcloud, and from **Deleted files** too.

## Related incidents

- [2026-12-13: big browser uploads stopped after 10 seconds](../incidents/2026-12-13-nextcloud-browser-uploads-stop-after-10-seconds.md)
