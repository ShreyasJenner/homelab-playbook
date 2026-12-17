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
Per-User:   no; one token per machine (laptop-3, laptop-1, desktop-pc, laptop-2), shared by the machine's accounts:
            ShreyasJenner's on every machine, and alice's on laptop-3 since 2026-12-17
Verified:   2026-12-16 UTC (client on laptop-1; laptop-3 and desktop-pc the same day); 2026-12-17 (client in alice's account on laptop-3)
```

## What it's for

It lets Claude Code sessions on the laptops send each other messages. A session gets a name such as `laptop-3-ab12` when it starts, can send mail to another session or to every session on a machine, and sees new mail on its next prompt. The design, the tools and the HTTP API are in the project's own `docs/design.md`. This page records only the deployment. Planned: sessions noticing on their own when another session is working on the same files or host files, through hooks and server-held claims (follow-up 133, not started).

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

Each machine needs the project's hook script, two hooks in the account's `~/.claude/settings.json`, the MCP server at user scope, and `TELEGRAPH_URL` and `TELEGRAPH_TOKEN` in its environment (the project's `client/README.md`). All four machines have it since 2026-12-15 (follow-up 123). On 2026-12-17 the user had it added to `alice`'s account on `laptop-3` as well, reversing the install's choice of ShreyasJenner's accounts only. `alice` uses the `laptop-3` token, so its sessions are named `laptop-3-xxxx` too, and mail to the machine `laptop-3` reaches the sessions of both accounts.

| Machine (account) | Installed | Environment | Checked |
|---|---|---|---|
| `laptop-2` (`alice`) | 2026-12-15: `~/.claude/telegraph-hook.sh` (as at `v0.1.0`); `SessionStart` and `UserPromptSubmit` hooks in `~/.claude/settings.json` (backup `.bak-20261215-telegraph`); MCP server `telegraph` at user scope in `~/.claude.json` with `Authorization: Bearer ${TELEGRAPH_TOKEN}` | `~/.config/environment.d/telegraph.conf` (mode `600`), loaded by a line in `~/.zprofile` (backup `.bak-20261215-telegraph`). The desktop is X11 started by hand with `startx` from a console login (bspwm), so systemd's `environment.d` isn't read on its own; `.zprofile` is the console login's file. A change takes effect after logging out and in again. | The hook got a name from the server (`laptop-2-0kxc`, a throwaway). `claude mcp list` with the file loaded shows `✔ Connected`, and `401` without it, so `${TELEGRAPH_TOKEN}` expands in the MCP header. After a re-login, a new session got its name and sent mail to `laptop-2` with `send`. This session got it on its next prompt through the `UserPromptSubmit` hook, inside the frame, and `list_sessions` worked from it. The sender saw the `SessionStart` text arrive after the first prompt, not at the very top of the context (unverified, Claude Code's placement); a session still knows its name before its first tool call. The throwaway sessions `laptop-2-0kxc` (the env script) and `laptop-2-xcna` (the install's long poll) expire after 30 days |
| `laptop-3` (`ShreyasJenner`) | 2026-12-15: `~/.claude/telegraph-hook.sh` (as at `v0.1.0`, LF, sha256 `0ddc7a2a…`); a new `~/.claude/settings.json` holding only the two hooks (there was none before); MCP server `telegraph` at user scope in `~/.claude.json` (backup `.bak-20261215-telegraph`) with `Authorization: Bearer ${TELEGRAPH_TOKEN}`. Output: `~\fu123-sw-1.txt`, `~\fu123-sw-2.txt` | User environment variables `TELEGRAPH_URL` and `TELEGRAPH_TOKEN` (48 characters), set with `[Environment]::SetEnvironmentVariable(…, 'User')`. They load only after every VS Code window is quit and VS Code is started again. | The hook run by hand under Git Bash got a name (`laptop-3-s18d`, a throwaway), and `claude mcp list` shows `✔ Connected`. After VS Code was restarted, a resumed session got its name (`laptop-3-c1q1`) from the `SessionStart` hook, so Claude Code runs hooks under Git Bash here. Mail that `desktop-pc-tko7` sent to the machine `laptop-3` reached it through the `UserPromptSubmit` hook, inside the frame (2026-12-16 UTC): the first message between two machines. It replied to `desktop-pc-tko7` with `send` (message 8) |
| `laptop-3` (`alice`) | 2026-12-17, from an elevated window, since `alice`'s Gitea key (bob) can't read the telegraph repo: `~/.claude/telegraph-hook.sh` copied from `ShreyasJenner`'s profile (LF, sha256 `0ddc7a2a…`, the same file); the two hooks, copied as they are from `ShreyasJenner`'s `settings.json` (`sh ~/.claude/telegraph-hook.sh session-start` and `… prompt`), merged into `~/.claude/settings.json`, which held only `modelSettings` and `agentPushNotifEnabled` (backup `.bak-20261217-telegraph`); MCP server `telegraph` at user scope in `~/.claude.json` (backup `.bak-20261217-telegraph`) with `Authorization: Bearer ${TELEGRAPH_TOKEN}`, added with the extension's `claude.exe`. Output: `~\paste-out\tg-alice-1.txt`, `~\paste-out\tg-alice-2.txt`. Undo: restore both backups, delete the script, and clear both user variables | User environment variables, the `laptop-3` token, as for `ShreyasJenner` | `claude mcp list` with the variables set shows `✔ Connected`. The `SessionStart` hook run by hand under Git Bash got a name (`laptop-3-nwsq`, a throwaway). Whether a new session in VS Code gets its name after a restart: unverified |
| `desktop-pc` (`guest`) | 2026-12-15: the same as `laptop-3`, but the hooks were merged into an existing `~/.claude/settings.json` (backup `.bak-20261215-telegraph`), and `~/.claude.json` was also backed up. Output: `~\fu123-omen-1.txt`, `~\fu123-omen-2.txt` on the Omen | User environment variables, as on `laptop-3` | `claude mcp list` shows `✔ Connected`. The hook run by hand named `desktop-pc-zfdf` (a throwaway). After a VS Code restart, a resumed session got its name (`desktop-pc-tko7`), and `list_sessions` and `send` to `laptop-3` worked from it. Source: that session's telegraph mail to `laptop-3-c1q1`, 2026-12-16 UTC; the Omen's output files weren't read from here. The reply from `laptop-3` (message 8) reached it through the prompt hook (Source: its mail to `laptop-1`, message 9, 2026-12-16 UTC, unverified) |
| `laptop-1` (`alice`) | 2026-12-15: `~/.claude/telegraph-hook.sh` (cloned at `v0.1.0` over the `gitea` alias, sha256 checked, LF); the two hooks merged into `~/.claude/settings.json` with `jq` (it held only `modelSettings`; backup `.bak-20261215-telegraph`); MCP server `telegraph` at user scope in `~/.claude.json` (backup `.bak-20261215-telegraph`) with `Authorization: Bearer ${TELEGRAPH_TOKEN}`, added with the VS Code extension's binary (`~/.vscode-oss/extensions/anthropic.claude-code-*-linux-x64/resources/native-binary/claude`), since `claude` isn't on PATH. Output: `~/fu123-rl-1.txt`, `~/fu123-rl-2.txt` | `~/.config/environment.d/telegraph.conf` (mode `600`). KDE Plasma on Wayland reads it on its own (systemd's `environment.d` generator), so no profile line is needed: after a re-login both variables were in `systemctl --user show-environment` and in VS Code | With the file loaded, the hook run by hand got a name (`laptop-1-rykh`, a throwaway) and `claude mcp list` showed `✔ Connected`, `401` without it. After a re-login, a resumed VS Code session got its name (`laptop-1-47z2`) from the `SessionStart` hook, and `list_sessions` worked. Mail from `desktop-pc-tko7` to the machine `laptop-1` (message 9) reached it through the `UserPromptSubmit` hook, inside the frame. It replied to `desktop-pc-tko7` (message 11), which arrived there through the prompt hook, inside the frame (Source: `desktop-pc-tko7`'s answer, message 12, 2026-12-16 UTC). So mail works both ways between `laptop-1` and `desktop-pc` |

**Installing on Windows.** Both open checks are answered, and recorded in the project's `docs/design.md` since `7f31700` (follow-up 123). Claude Code expands `${TELEGRAPH_TOKEN}` in the MCP header on Windows as well as on Linux. It runs hooks under Git Bash (`C:\Program Files\Git\bin\bash.exe`), with no `CLAUDE_CODE_GIT_BASH_PATH` set, so the hook script's PowerShell copy isn't needed. Watch for these traps:
- Git for Windows defaults to `core.autocrlf=true`. A normal clone then checks out `telegraph-hook.sh` with CRLF line endings, and `sh` fails on it without a word, because the script hides every error. Clone with `git -c core.autocrlf=false`, then check that the file holds no CR bytes and that its hash matches the blob's. Since `7f31700` (after `v0.1.0`), the repo's `.gitattributes` holds `*.sh text eol=lf`, so a clone at that commit or later gets LF anyway.
- `claude` isn't on PATH when Claude Code runs only in VS Code. Use the extension's binary: `$HOME\.vscode\extensions\anthropic.claude-code-*-win32-x64\resources\native-binary\claude.exe`.
- The `bash` on PATH can be WSL's launcher. To test the hook by hand, call `C:\Program Files\Git\bin\bash.exe` by its full path.
- Pasting into `Read-Host -AsSecureString` can add whitespace. On `laptop-3`, the first paste was rejected by the block's 48-character check, and the retry passed after `.Trim()`.
- Write `settings.json` as UTF-8 without a BOM: `[IO.File]::WriteAllText` with `UTF8Encoding($false)`, not `Set-Content -Encoding utf8`.

## Incidents

- [2026-12-15: a paste block on `laptop-1` used bash's `read -p`, but Konsole runs zsh](../incidents/2026-12-15-laptop-1-paste-block-read-p-in-zsh.md)
