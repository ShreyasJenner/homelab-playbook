# Gitea Actions runner

```
Status:     live (since 2026-12-15)
Host:       homelab
Exposure:   none: it publishes no port, and only connects out (to Gitea through Caddy, to github.com and to
            docker.gitea.com). ufw lets its subnet, 172.16.0.0/24, reach 443
URL:        none; it's listed in the telegraph repo's Settings → Actions → Runners
Config:     ~/docker/gitea-runner/ (docker-compose.yml; data/ → /data: config.yaml, and .runner, which holds the
            runner's token: filter it, never cat it); named volume gitea-runner_docker → /var/lib/docker
Depends on: Gitea; Caddy and the ufw rule (it reaches Gitea at https://gitea.example.com); github.com (actions);
            docker.gitea.com (the job image)
Verified:   2026-12-15
```

## What it's for

It runs the CI for Gitea repos. Gitea Actions reads a repo's `.github/workflows/*.yml` on every push and queues its jobs, but Gitea doesn't run them itself: a runner asks Gitea for jobs that match its labels, starts a fresh container for each, runs the steps, and sends back the log and the result, which shows as ✓ or ✗ on the commit. Without a runner, runs stay `queued` for ever.

It was set up for `ShreyasJenner/telegraph`, whose 10 runs had queued since its first push (follow-up 123). It serves only that repo.

## Why this one

`gitea/runner` is Gitea's own runner, formerly `act_runner`. Its v6 README (2026-12-15) names the image `gitea/runner` and the binary `gitea-runner`, and requires Gitea 1.26.2 or newer. Gitea `28.2.0` is a later numbering, and registration worked. docs.gitea.com still describes the 5.x series, with the old `act_runner` names.

The **dind** image runs its own Docker daemon inside the container, so jobs never touch the host's Docker. It needs `--privileged`. The rootless variant also needs `--privileged`, and rootless Docker support on the host, which wasn't checked, so it wasn't used.

## How it's set up

Decisions from the install's grilling (2026-12-15): repo scope, no Docker inside jobs, a pinned image, capacity 1, and no Kuma monitor or Homepage tile (no HTTP endpoint and no web page; a dead runner shows as runs stuck in `queued`, and `gt runner list -R ShreyasJenner/telegraph` shows `offline`).

- **Image `gitea/runner:6.2.0-dind`, pinned**: `gitea-runner v6.2.0`, Alpine, `s6-svscan` as the entrypoint, Docker 29.10.0 inside. `restart: always`, `privileged: true`, container `gitea-runner`.
- **Environment** (read by the image's `run.sh`): `GITEA_INSTANCE_URL=https://gitea.example.com`, `GITEA_RUNNER_NAME=homelab`, `GITEA_RUNNER_LABELS=ubuntu-latest:docker://docker.gitea.com/runner-images:ubuntu-latest`, `CONFIG_FILE=/data/config.yaml`, and `GITEA_RUNNER_REGISTRATION_TOKEN_FILE=/data/registration-token`. The compose file holds no secret, so there's no `.env`.
- **`data/config.yaml`** sets only `runner.capacity: 1` and `container.docker_host: "-"`; every other key is at its default. The full example, from `gitea-runner config generate`, is `~/docker/gitea-runner/config-default.yaml`, beside the compose file. Nothing reads it, and Compose doesn't pick up that name. It was `~/gitea-runner-config-default.yaml` until follow-up 131 moved it (verified 2026-12-17).
- **Registration:** repo scope, `ShreyasJenner/telegraph`. The token went from `gt runner token -R ShreyasJenner/telegraph` on `laptop-2` straight through `ssh homeserver` into `data/registration-token` (mode `600`), never shown. `run.sh` registers only when `data/.runner` is missing or empty, and the token file was deleted once it had worked. `data/.runner` and `data/.runner.lock` are root's, mode `600`. To register again (after losing `data/.runner`, or to change scope), put a new token in the same file the same way, delete `data/.runner`, and recreate the container. The registration token stays valid until it's reset in the repo's runner settings.
- **Network:** the stack's default network is pinned to **`172.16.0.0/24`**, outside Docker's default pool (172.17 and up), so no other stack can be given it. `https://gitea.example.com` resolves to the tailnet address, and ufw allows 443 only on `tailscale0`, so a container's request timed out (pre-check, 2026-12-15). The rule `443/tcp ALLOW 172.16.0.0/24` (comment `gitea-runner jobs to Caddy`) fixes that, for the runner and its jobs alike: job traffic leaves the inner daemon NATed to the runner's address. Backups: `/etc/ufw/user.rules.bak-20261215-runner` and `user6.rules.bak-20261215-runner`. Undo: `sudo ufw delete allow from 172.16.0.0/24 to any port 443 proto tcp`.
- **Volumes:** `./data → /data` is inside `~/docker`, so restic covers the registration. The inner daemon's images (`runner-images:ubuntu-latest` and job layers) are in the named volume `gitea-runner_docker`, which restic doesn't cover. That's deliberate: it's a cache.
- **Jobs:** each job gets a fresh `docker.gitea.com/runner-images:ubuntu-latest` container on its own network inside the runner. Actions such as `actions/checkout` are downloaded from github.com (Gitea's `[actions]` section isn't set, so `DEFAULT_ACTIONS_URL` is `github`). The runner copies in its own Node (v24) to run them. `actions/setup-node`'s npm cache goes to the runner's built-in cache server. The daemon logs `exec … /var/run/act/node/…/bin/node: no such file or directory` once at the start of a job. That's the runner checking before it copies Node in, not a failure.
- **Nightly backup:** the 02:30 run stops every project in `~/docker`, this one included, for a minute or two. A job running then fails and needs a rerun (`gt run rerun <n> -R ShreyasJenner/telegraph`).
- In `DEFAULT_STACKS` (backup `stacks.sh.bak-20261215-runner`). The tag is pinned, so `stacks.sh update` doesn't change it. To update, change the tag and run `sudo docker compose up -d`.

First result (2026-12-15): all 11 queued telegraph runs ran in about 5 minutes. `test` passed on every one. `docker` (runs 10 and 11) failed as expected (below).

### Docker inside jobs

Jobs have no Docker: `container.docker_host: "-"` means the runner finds the inner daemon but doesn't mount it into job containers. Telegraph's `docker` job (`npm run test:docker`) fails with `failed to connect to the docker API at unix:///var/run/docker.sock … no such file or directory`. The Docker CLI is in the job image.

Ways a job could reach the runner's own daemon, none of them enabled or tested (reported to the telegraph session on 2026-12-15):

1. **Socket.** The inner daemon listens on `unix:///var/run/docker.sock` inside the runner container (`root:docker`, `660`). With `container.docker_host` empty (the default), the runner mounts it into job containers, per the v6 example config.
2. **TCP with TLS.** The inner daemon also listens on `[::]:2376` (`DOCKER_TLS_CERTDIR=/certs`; client certificates in `/certs/client`: `ca.pem`, `cert.pem`, `key.pem`). A job could use `DOCKER_HOST=tcp://<job network gateway>:2376` with `DOCKER_TLS_VERIFY=1` and the certificates mounted through `container.volumes` and `container.valid_volumes`.
3. **Ports.** Either way the daemon runs in the runner container's network namespace, not the job's. `docker run --publish 127.0.0.1::8080` then binds the runner container's loopback, which the job can't reach at `127.0.0.1`.

**Both routes make every workflow root on homelab**: a workflow could start a `--privileged` container on a daemon that itself runs `--privileged`.

**Decided (user, 2026-12-15, in the telegraph install session): the Docker test stays off.** Neither the socket nor the TLS port goes into jobs. Since telegraph `6a1856f` (2026-12-15), its `test.yml` runs the `docker` job only on GitHub (`if: github.server_url == 'https://github.com'`), so Gitea skips it instead of failing it (from the workflow; a Gitea run showing it skipped is unverified). On GitHub it passes: the first run after telegraph was published (run 50564481003, `401afb7`, 2026-12-20 01:21 UTC) ran `docker` in 31 s (checked with `gh run view`, 2026-12-19).

### Security

- **The ufw rule opens all of Caddy to jobs**, not just Gitea. Caddy runs in host network mode with one wildcard site, so a job container can reach every `*.example.com` route, and not all of them ask for a login. Containers could probably already reach the ports published on `0.0.0.0` (Gitea's 8310 among them), because Docker bypasses ufw. Restricting the subnet to the `gitea` host in the Caddyfile is follow-up 129.
- Anyone who can push a workflow to telegraph runs code here: ShreyasJenner, and anyone given write access. The runner sees only telegraph's jobs and secrets.
- The runner container is `--privileged`. Jobs themselves aren't, and have no Docker (above).
