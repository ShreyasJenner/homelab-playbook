# Updating containers

A procedure rather than a fix. Containers are updated with `~/docker/stacks.sh`, **run with `sudo`**.

## Before

- **Nothing updates automatically.** The nightly backup restarts every container with `docker compose stop`/`start`, which keeps the same image. There's no cron job, update timer or Watchtower (verified 2026-12-04). Updates happen only when this procedure is run, after reading the release notes. That's deliberate: a nightly pull was considered and rejected on 2026-12-04, because almost every image follows `latest` ([incident](../incidents/2026-12-04-containers-never-updated-by-backup.md)).
- **Not around 02:30**, when the nightly backup stops every stack.
- **Know what a plain `update` covers.** It acts on `DEFAULT_STACKS` in the script, which covers every live stack since 2026-10-30 (`gitea` and `vaultwarden` were added; follow-up 12). `./stacks.sh list` prints it.
- **Read what each `latest` would jump to.** Print what's running with the versions block below, then compare each with the project's newest release and read the notes in between. Look for majors and migrations above all. On 2026-12-08 that meant Memos v0.31 → 26.11, which went through two database migrations.
- **Back up a database the notes say to back up.** For a SQLite service, stop it, `sudo cp -a data data.bak-YYYYMMDD`, then start it again. That's how Memos was done on 2026-12-08.
- **Save the running digests.** The script's prune deletes the old images, so write them down first (block below). Roll back from that file.
- **Know the special cases:**
  - Gitea is pinned to a version tag, so `update` doesn't change it; edit the tag to upgrade.
  - Jellyfin is pinned to its major version, `jellyfin/jellyfin:12` (since 2026-11-27), so `update` brings 12.x releases only. Before moving to 13, check that the Ani-Sync plugin has a 13.x build ([Jellyfin](../services/jellyfin.md)).
  - Nextcloud is pinned to its major version, `nextcloud:35` (since 2026-12-08), because it can't skip a major. Raise it one major at a time ([Nextcloud](../services/nextcloud.md#updating)).
  - **Caddy is built from a Dockerfile** (`build: .`, verified 2026-12-08), so `update` doesn't change it. Rebuild it on its own (below).
  - cAdvisor is pinned to `ghcr.io/google/cadvisor:v0.61.1` (since 2026-12-12), so `update` doesn't change it; edit the tag to upgrade. Its old `gcr.io/cadvisor/cadvisor:latest` stopped at v0.55.1 ([Monitoring stack](../services/monitoring.md)).
  - Everything else follows `latest` (Uptime Kuma `:2`, Memos `:stable`, Syncthing `:2`), so an update can bring breaking changes, as happened with a Loki config change.

Versions and digests, read-only:

```bash
mkdir -p ~/paste-out; {
for c in $(sudo docker ps --format '{{.Names}}'); do
  img=$(sudo docker inspect -f '{{.Image}}' "$c")
  echo "$c  $(sudo docker inspect -f '{{.Config.Image}}  {{index .Config.Labels "org.opencontainers.image.version"}}' "$c")  $(sudo docker image inspect -f '{{.Created}}' "$img" | cut -c1-10)"
done | sort | column -t
for c in $(sudo docker ps --format '{{.Names}}'); do
  echo "$c  $(sudo docker inspect -f '{{.Config.Image}}' "$c")  $(sudo docker image inspect -f '{{join .RepoDigests " "}}' "$(sudo docker inspect -f '{{.Image}}' "$c")")"
done | sort > ~/update-digests-before-$(date +%Y%m%d).txt
} 2>&1 | tee ~/paste-out/update-versions-$(date +%Y%m%d).txt
```

## Run

```bash
cd ~/docker
sudo ./stacks.sh update                # every stack in the default list
sudo ./stacks.sh update vaultwarden    # or just the ones named
```

**`sudo` is needed:** the script calls `docker` itself, and `alice` isn't in the `docker` group. Without it, every stack fails with `permission denied while trying to connect to the docker API` ([2026-12-08](../incidents/2026-12-08-stacks-sh-docker-permission-denied.md)). Under `sudo`, `$HOME` is `/root`. The script doesn't use it, but a compose file or `.env` that used `~/` or `$HOME` would get the wrong path, and none did on 2026-12-08. Check before adding one: `grep -n -o -E '(\$\{?HOME\}?|~)/[^ :"]*' ~/docker/*/docker-compose.y*ml ~/docker/*/.env`.

Read the output for `!! <stack> failed` lines. The script carries on after a failure and exits with 1. The pull progress is long, so read it filtered: `grep -E '^(==>|!!)|exit:|[Ee]rror'`.

After the loop, `update` runs `docker image prune -f` (`==> prune: dangling images`). That removes the old images the update left untagged, so the previous version is gone locally; see [Roll back](#roll-back). It runs even if a stack failed. Added 2026-10-30.

**Caddy**, on its own. Every `*.example.com` page is down for a few seconds while it recreates:

```bash
cd ~/docker/caddy
sudo docker tag caddy-caddy:latest caddy-caddy:pre-$(date +%Y%m%d)    # the undo
sudo docker compose build --pull && sudo docker compose up -d
sudo docker exec caddy caddy version
sudo docker exec caddy caddy list-modules | grep dns.providers        # dns.providers.<provider>
# Undo: sudo docker tag caddy-caddy:pre-YYYYMMDD caddy-caddy:latest && sudo docker compose up -d --no-build
```

The Dockerfile builds `caddy:builder` with `xcaddy build --with github.com/caddy-dns/<provider>` and copies the binary into `caddy:latest`, so a rebuild brings the newest Caddy and the newest plugin ([Caddy](../services/caddy.md)).

## After

```bash
sudo docker ps -a --filter status=exited --filter status=restarting --format '{{.Names}}\t{{.Status}}'   # anything down?
sudo docker ps --filter health=unhealthy --format '{{.Names}}'
sudo docker exec -u www-data nextcloud_app php occ status 2>&1 | grep -E 'versionstring|maintenance|needsDbUpgrade'
for h in $(grep -o -E 'host [a-z0-9.-]+\.example\.com' ~/docker/caddy/Caddyfile | awk '{print $2}' | sort -u); do
  curl -s -o /dev/null -m 10 --resolve "$h:443:127.0.0.1" -w "%{http_code}  $h\n" "https://$h"
done
```

- Every hostname should answer 200, a 302 to a login, 401 for `lyrics` (LRCGET's basic auth) or 404 for `tasksync` (Mindwtr's sync server has nothing at `/`).
- Look for migration and error lines in the logs of the services that had a major or a migration: `sudo docker logs --since 20m <name> 2>&1 | grep -i -E 'error|fatal|panic|migrat' | tail -5`. Right after a restart, Loki's `empty ring` and Alloy's `No such container` (an ID from before the recreate) are expected.
- Check Uptime Kuma is all green.
- Images that no container uses at all (retired stacks) aren't dangling, so the script's prune leaves them. Check `sudo docker system df` now and then; on 2026-10-30 `sudo docker image prune -a -f` and `sudo docker builder prune -f` reclaimed 51 GB and 20 GB.

## Roll back

Pin the previous image tag or digest in the stack's compose file (`image: <name>:<old version>` or `image: <name>@sha256:…`, from the digests file saved before), then `sudo docker compose up -d`, which pulls it again (the script's prune deleted the local copy). The nightly backup also writes `~/docker/.image-manifest.txt`, which records the image digests that were running; restic keeps older copies. A database the new version migrated may not open in the old one: restore its `data.bak-YYYYMMDD` copy too.

## Last run: 2026-12-08 (follow-up 101)

Every default stack except `syncthing` (v2.2.0 had come out that day; updated on its own on 2026-12-12, follow-up 110), then Caddy. Digests from before: `~/fu101-digests-before.txt`. Before → after:

| Container | Before | After |
|---|---|---|
| nextcloud_app | 35.0.1 (`:latest`) | 35.0.3 (`:35`) |
| memos | v0.31.0 | 26.11.3 (schema 0.31.8 → 26.11.1) |
| navidrome | 0.64.2 | 0.65.0 |
| caddy | v2.11.7 | v2.11.9 |
| homepage a, b | v2.6.0 | v2.9.1 |
| mindwtr-app, -cloud | 1.3.7 | 1.3.9 |
| vaultwarden | 1.37.4 | 1.37.5 |
| ntfy | image of 2026-08-27 | 2.38.4 |
| actual-budget | image of 2026-10-02 | image of 2026-12-01 (26.12.0) |
| euro-office | image of 2026-10-24 | image of 2026-11-13 (9.3.8) |
| grafana, loki, alloy, prometheus, node-exporter | images of 2026-07-14 to 2026-08-27 | images of 2026-11-05 to 2026-12-07 |
| uptime-kuma | image of 2026-08-01 | image of 2026-12-01 (2.5.13) |
| lrcget | image of 2026-10-24 | image of 2026-12-05 |
| nextcloud_db | 10.6.28 | same versions, new builds |
| unchanged | | kavita, jellyfin 12.4, gitea 28.2.0, cadvisor, syncthing 2.1.7 |

The versions in brackets are from the projects' release lists on that date, where the image carries no version label.

## Related incidents

- [2026-10-04: `stacks.sh` found no compose files](../incidents/2026-10-04-stacks-sh-no-compose-file-found.md)
- [2026-12-04: no container had been updated since about 2026-10-30](../incidents/2026-12-04-containers-never-updated-by-backup.md)
- [2026-12-08: `stacks.sh update` was denied the Docker socket](../incidents/2026-12-08-stacks-sh-docker-permission-denied.md)
