# Gitea

```
Status:     live (since about 2026-10-21)
Host:       homelab
Exposure:   tailnet-only: web through Caddy; SSH through Tailscale Serve TCP (:8313 → localhost:8312).
            8310 and 8312 are published on 0.0.0.0, so also reachable from the home LAN
URL:        https://gitea.example.com
            SSH: git@gitea:<owner>/<repo>.git, through the client's ~/.ssh/config alias `gitea`
Config:     ~/docker/gitea/ (docker-compose.yml; .env: LOCAL_WEBSERVER_PORT=8310, LOCAL_SSH_PORT=8312, UID, GID;
            gitea/ → /data; app.ini at ~/docker/gitea/gitea/gitea/conf/app.ini — never cat it, it holds secrets)
Depends on: Caddy (web); Tailscale Serve (SSH); SQLite (built in)
Per-User:   yes; two accounts, ShreyasJenner (admin) and bob, which can push to
            ShreyasJenner/homeserver-repo (Source: ssh -T and push --dry-run, 2026-11-28). Both use TOTP 2FA
            (since 2026-12-10); each scratch token is in Vaultwarden
Verified:   2026-12-15 (the gt CLI on laptop-2); 2026-12-10 (app.ini [server], 2FA, SSH, clone URLs);
            2026-11-28 (accounts, SSH from the Surface's Windows); the rest 2026-10-28
```

## What it's for

Hosting personal Git repos, including this Playbook.

## How it's set up

- Image **`docker.gitea.com/gitea:28.2.0`, pinned**, so `stacks.sh update` won't change it until the tag is edited. `restart: always`, network `gitea_gitea`.
- The compose service is **`server`** and the container is **`gitea`**: use `sudo docker compose exec server …` from `~/docker/gitea`, or `sudo docker exec gitea …` ([2026-12-10](../incidents/2026-12-10-gitea-precheck-wrong-compose-service.md)). Nothing in the compose file, `.env` or the container's environment sets a `GITEA__…` variable (2026-12-10), so `app.ini` is the only source of settings.
- `USER_UID`/`USER_GID` 1000. Mounts: `~/docker/gitea/gitea → /data`, plus `/etc/timezone` and `/etc/localtime` read-only.
- Ports: `8310 → 3000` (web) and `8312 → 22` (the image's own SSH server).
- **`app.ini` `[server]`** (2026-12-10, follow-up 18): `DOMAIN = gitea.example.com`, `SSH_DOMAIN = gitea`, `ROOT_URL = https://gitea.example.com/`, `HTTP_PORT = 3000`, `SSH_LISTEN_PORT = 22`, `DISABLE_SSH = false`. `SSH_PORT` isn't set, so it defaults to `22`. `SSH_DOMAIN` defaults to `DOMAIN`, so it's pinned to `gitea`: the SSH clone URL has to stay `git@gitea:…` to work with the alias below. The startup log shows `AppURL(ROOT_URL): https://gitea.example.com/`, and the OIDC issuer (`/.well-known/openid-configuration`) follows it. The backup from before the change is `app.ini.bak-20261210`.
- Before that change, `ROOT_URL` was `http://homelab.tail0000.ts.net:8310` with `DOMAIN = gitea`, not the `https://gitea` recorded on 2026-10-28. `app.ini` was last written on 2026-10-30 at 15:24, and nothing in the Playbook says why.
- This Gitea version builds a page's links from the request's host, so a page fetched from `localhost:8310` shows `http://localhost` links whatever `ROOT_URL` says. `ROOT_URL` still sets the clone URLs and the OIDC issuer.
- `[service]`: `DISABLE_REGISTRATION = true`, `REQUIRE_SIGNIN_VIEW = true`. `DB_TYPE = sqlite3`.
- **Gitea writes env settings into `app.ini`.** Removing an env var from compose doesn't undo it; edit `app.ini` and restart ([2026-10-24](../incidents/2026-10-24-gitea-down-after-app-ini-edits.md)).
- Health: `https://gitea.example.com/api/healthz` returns `"status": "pass"`. Uptime Kuma doesn't monitor Gitea.

### SSH and clone URLs

SSH reaches the container only through the Serve TCP entry (`tailscale serve --bg --tcp=8313 tcp://localhost:8312`). Caddy can't carry SSH, and a `tailscale serve reset` wipes the entry.

The clone URLs Gitea shows (`git@gitea:…`) only work on a machine with this alias in `~/.ssh/config`:

```
Host gitea
    HostName homelab.tail0000.ts.net
    User git
    Port 8313
    IdentityFile ~/.ssh/id_gitea
```

Add `IdentitiesOnly yes` if the agent offers the wrong key first. Gitea's SSH host key is ED25519 `SHA256:hETaxYMDaj+6pies2qmI9XuT8KSlVAfAuFveAUTyj8I` (checked from `/data/ssh` in the container, 2026-11-28). Check it before trusting a new client's first connection.

The repo page shows `git@gitea:ShreyasJenner/homeserver-repo.git` as its SSH clone URL (checked 2026-12-10). Clients using the alias:

| Client | Key in Gitea | Gitea account |
|---|---|---|
| The Surface's Linux (`laptop-1`) | "Laptop" | ShreyasJenner |
| The Surface's Windows, account `alice` | `alice@laptop-3` (`~/.ssh/id_gitea`, since 2026-11-28) | bob |
| The Surface's Windows, account `ShreyasJenner` | `ShreyasJenner@laptop-3` (`~/.ssh/id_gitea`, since 2026-11-28) | ShreyasJenner |

**Deploy keys:** homelab itself clones `ShreyasJenner/telegraph` with that repo's read-only deploy key `homelab (read-only)` (`~/.ssh/id_telegraph_deploy`, since 2026-12-15). It goes through its own alias `gitea-local` (`127.0.0.1:8312`, `IdentitiesOnly yes`), not through Tailscale Serve, so the URL is `git@gitea-local:ShreyasJenner/telegraph.git`. Gitea answers `ssh -T` with "successfully authenticated with an SSH deploy key". See [Telegraph](telegraph.md).

**Use SSH rather than HTTPS on clients with Git Credential Manager.** Over HTTPS, GCM signs in with Gitea OAuth on its own, and the first push more than an hour after the last one fails ([2026-11-28](../incidents/2026-11-28-gitea-first-https-push-fails.md)). The Omen's `alice` clone of `homeserver-repo` is still on HTTPS (follow-up 88). Its `~/.gitconfig` sets `credential.https://gitea.example.com.provider generic`, and Windows Credential Manager holds OAuth entries for it (user `OAUTH_USER`, plus a refresh token), not a password (2026-12-10).

**2FA and git:** SSH isn't affected. GCM's OAuth sign-in goes through the browser, which asks for the code. Git or API access with an account's plain password no longer works, and needs an access token instead.

**Push identity:** the SSH key decides which Gitea account a push is credited to. Commit authorship comes from `user.name`/`user.email`. A per-remote identity is set with `[includeIf "hasconfig:remote.*.url:git@gitea:*/**"]` → `~/.gitconfig-gitea` (git 2.36 or newer; the block goes after the default `[user]`). Check with `git config --show-origin user.email`.

### The `gt` CLI

`gt` is Gitea's official CLI, which replaces `tea`. It needs Gitea 28 or newer. The Omen's Linux (`laptop-2`, user `alice`) has it from the Arch package `gitea-cli` (2.1.0). Its settings are in `~/.config/gitea-cli/` (`config.yml` and `hosts.yml`, which `gt config path` prints). As of 2026-12-15:

- `default_host` is `https://gitea.example.com`, and the account is ShreyasJenner.
- **It signs requests with the SSH key `~/.ssh/id_gitea` (method `httpsign`)** rather than using an access token, so it stores no token. `gt auth status --verify` shows the method and whether the credential works.
- **`ssh_host` is `gitea:22`**, so `gt` knows which remotes belong to the instance. `gt` reads `git@gitea:…` literally, as host `gitea` on port 22, and doesn't look up the alias in `~/.ssh/config`. Without the setting, `gt` couldn't find the repository in a clone. It was set with `gt config set ssh_host gitea:22 --host https://gitea.example.com` (backup `hosts.yml.bak-20261215`).
- **`git_protocol` is `ssh`** (in `config.yml`; the instance inherits it), so `gt repo clone` and new remotes use SSH (above), not the default `https`. It was set with `gt config set git_protocol ssh` (backup `config.yml.bak-20261215`).
- Don't run `gt auth setup-git`. It makes git use `gt` for HTTPS pushes, and this Gitea's clients use SSH.

`gt doctor`, run in a clone, checks the config, instance, account, repository and SSH mapping. On 2026-12-15 it passed everything in `homeserver-repo` except the warning that no git credential helper is set up, which is expected.

### Actions

Gitea Actions is on: `app.ini` has no `[actions]` section, so the defaults apply, and actions are downloaded from github.com. A repo's workflows run only on a runner registered for it. Since 2026-12-15, one runner, `homelab`, serves `ShreyasJenner/telegraph` alone ([Gitea Actions runner](gitea-runner.md)). Every other repo has none, so a workflow pushed there stays `queued`. `gt runner list -R <owner>/<repo>` shows a repo's runners, and `gt run list` its runs.

## Known issues

- Registration is off, so accounts are made by the admin.
- **HTTPS clones that use Git Credential Manager** fail on the first push after an hour: "Failed to authenticate user", and the retry works. GCM's OAuth access token from Gitea expires after 1 h, and GCM doesn't check its age. Use SSH ([runbook](../runbooks/gitea-https-push-fails-authentication.md)).

## Runbooks

- [Gitea SSH clone or push fails](../runbooks/gitea-ssh-clone-or-push-fails.md)
- [Gitea HTTPS push fails with "Failed to authenticate user"](../runbooks/gitea-https-push-fails-authentication.md)
- [A service URL returns 502 or closes the connection](../runbooks/service-url-returns-502.md)
- [Connection reset after choosing or changing a port](../runbooks/connection-reset-after-port-change.md)
- [A service's address changed](../runbooks/service-address-changed.md)

## Incidents

- [2026-10-22: SSH clone closed the connection](../incidents/2026-10-22-gitea-ssh-clone-connection-closed.md)
- [2026-10-24: Gitea down after `app.ini` edits](../incidents/2026-10-24-gitea-down-after-app-ini-edits.md)
- [2026-11-28: The first HTTPS push fails, and the retry works](../incidents/2026-11-28-gitea-first-https-push-fails.md)
- [2026-12-10: A pre-check used the wrong compose service name](../incidents/2026-12-10-gitea-precheck-wrong-compose-service.md)
