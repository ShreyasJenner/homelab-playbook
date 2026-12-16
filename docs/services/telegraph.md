# Telegraph

```
Status:     live (since 2026-12-15)
Host:       homelab
Exposure:   tailnet-only (9471 is published on 127.0.0.1 only, so not reachable from the home LAN)
URL:        https://telegraph.example.com (MCP at /mcp; hooks at /v1/hooks/*; long poll at /v1/wait; /healthz)
Config:     ~/docker/telegraph/ (docker-compose.yml, .env, data/ → /data: telegraph.db);
            source: ~/src/telegraph, a read-only clone at the release tag; ~/.ssh/id_telegraph_deploy and the
            ~/.ssh/config alias gitea-local
Depends on: Caddy; Gitea (only to fetch a new release)
Per-User:   no; one token per machine (laptop-3, laptop-1, desktop-pc, laptop-2), for ShreyasJenner's accounts only
Verified:   2026-12-15
```

## What it's for

It lets Claude Code sessions on the laptops send each other messages. A session gets a name such as `laptop-3-ab12` when it starts, can send mail to another session or to every session on a machine, and sees new mail on its next prompt. The design, the tools and the HTTP API are in the project's own `docs/design.md`. This page records only the deployment.

## Why this one

It's a side project written for this, and doubles as a resume project. It was chosen over Claude Code's built-in Remote Control with `SendMessage`, and over a Syncthing folder used as a mailbox (follow-up 123, settled by grilling on 2026-12-15). The code is its own Gitea repo, `ShreyasJenner/telegraph` (MIT), which holds no deployment details (ADR 0006). It will be published to GitHub through `/homelab-publish` once follow-up 126 is done.

## How it's set up

- **Source:** `~/src/telegraph`, cloned over Gitea's own SSH (`127.0.0.1:8312`) through the alias `gitea-local`, with the repo's read-only deploy key `homelab (read-only)` (`~/.ssh/id_telegraph_deploy`). The clone's push URL is set to `DISABLED-read-only-clone`. It's checked out at **`v0.1.0`** (`470d1df`). Gitea requires sign-in even to view a repo, which is why the host needs a key at all.
- **Image:** built on the host from that clone (`build: ../../src/telegraph`; image `telegraph-telegraph`, from `node:22-slim`). There's no `image:` key, so `stacks.sh pull` and `update` skip it, as they skip Caddy.
- **Container:** `telegraph`, `restart: unless-stopped`, running as the image's `node` user (uid 1000, the same as `alice`). Host port **`127.0.0.1:9471` → `8080`**. Mount `~/docker/telegraph/data → /data` (`telegraph.db`, SQLite in WAL mode). The project's `compose.example.yml` uses a named volume; it's a bind mount here so restic covers it. The healthcheck is the project's: `/healthz` from inside the container.
- **Tokens:** `.env` holds one key, `TELEGRAPH_MACHINES=laptop-3:<TOKEN>,laptop-1:<TOKEN>,desktop-pc:<TOKEN>,laptop-2:<TOKEN>`. Each token is 48 letters and digits, generated in Vaultwarden, where it's saved as `telegraph <machine>`. `.env` is mode `600`. The server stamps a message's sender from the token, so a token is what a machine is. Everything else is at the project's defaults: read mail is kept 7 days, unread 30, and sessions unseen for 30 days are dropped.
- **Caddy:** `@telegraph host telegraph.example.com` → `reverse_proxy localhost:9471` (backup `Caddyfile.bak-20261215`). `GET /v1/wait` can hold a response for up to 300 s. Caddy has no timeout set, and a 65 s wait came back through it intact (2026-12-15).
- **Logs:** JSON lines on stdout, which Alloy ships to Loki with the other containers' logs. They never hold message bodies or tokens.
- **Uptime Kuma:** HTTP monitor `https://telegraph.example.com/healthz`, so it also covers the Caddy route and the certificate (user, 2026-12-15). No Homepage tile: there's no web page to open.
- In `DEFAULT_STACKS` (after `syncthing`; backup `stacks.sh.bak-20261215-telegraph`). Restic backs up `data/` with the stack stopped. The nightly stop also drops any open long poll, which the client simply starts again.
- A throwaway session `install-check` on `laptop-2` was registered by the install's long-poll test. Retention drops it after 30 days.

### Updating to a new release

The server is built only from release tags, and rolled back by checking out the previous one.

```bash
cd ~/src/telegraph && git fetch --tags && git -c advice.detachedHead=false checkout vX.Y.Z
cd ~/docker/telegraph && sudo docker compose up -d --build
curl -sS -i https://telegraph.example.com/healthz | head -1
```

### Clients

Each machine needs the project's hook script, two hooks in the account's `~/.claude/settings.json`, the MCP server at user scope, and `TELEGRAPH_URL` and `TELEGRAPH_TOKEN` in its environment (the project's `client/README.md`). Follow-up 123 tracks the rest.

| Machine (account) | Installed | Environment | Checked |
|---|---|---|---|
| `laptop-2` (`alice`) | 2026-12-15: `~/.claude/telegraph-hook.sh` (as at `v0.1.0`); `SessionStart` and `UserPromptSubmit` hooks in `~/.claude/settings.json` (backup `.bak-20261215-telegraph`); MCP server `telegraph` at user scope in `~/.claude.json` with `Authorization: Bearer ${TELEGRAPH_TOKEN}` | `~/.config/environment.d/telegraph.conf` (mode `600`), loaded by a line in `~/.zprofile` (backup `.bak-20261215-telegraph`). The desktop is X11 started by hand with `startx` from a console login (bspwm), so systemd's `environment.d` isn't read on its own; `.zprofile` is the console login's file. A change takes effect after logging out and in again. | The hook got a name from the server (`laptop-2-0kxc`, a throwaway). `claude mcp list` with the file loaded shows `✔ Connected`, and `401` without it, so `${TELEGRAPH_TOKEN}` expands in the MCP header. After a re-login, a new session got its name and sent mail to `laptop-2` with `send`. This session got it on its next prompt through the `UserPromptSubmit` hook, inside the frame, and `list_sessions` worked from it. The sender saw the `SessionStart` text arrive after the first prompt, not at the very top of the context (unverified, Claude Code's placement); a session still knows its name before its first tool call. The throwaway sessions `laptop-2-0kxc` (the env script) and `laptop-2-xcna` (the install's long poll) expire after 30 days |
| `laptop-1`, `laptop-3` (`ShreyasJenner`), `desktop-pc` | not yet | | |
