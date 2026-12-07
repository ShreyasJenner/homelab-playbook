# Invidious

```
Status:     retired 2026-12-07 (→ none)
Host:       homelab
Config:     ~/docker/invidious/ and the named volumes invidious_postgresdata, invidious_companioncache (left in place)
```

## Why retired

It was used seldom. It ran from 2026-09-23 as a private YouTube frontend.

## What replaced it

Nothing.

## How it was removed (2026-12-07)

- `docker compose down` removed `invidious-invidious-1`, `invidious-companion-1`, `invidious-invidious-db-1` and the `invidious_default` network. Ports `3000` and `127.0.0.1:8282` are closed.
- `invidious` is commented out in `DEFAULT_STACKS` in `~/docker/stacks.sh`, so `stacks.sh update` doesn't start it again.
- The hourly restart timer was disabled: `sudo systemctl disable --now invidous-restart.timer` (spelled that way).
- The [Caddy](caddy.md) route `youtube` was deleted, so the name now falls into the `abort`.
- The [Homepage](homepage.md) tiles were deleted from `config_a` and `config_b`.
- The images `quay.io/invidious/invidious:latest`, `quay.io/invidious/invidious-companion:latest` and `postgres:14` (used by nothing else) were deleted.
- The ufw rule `3407/tcp` from `192.0.2.0/20`, a leftover of Invidious's old Serve port and of [Materialious](materialious.md), was deleted. Backup: `/etc/ufw/user.rules.bak-20261207`.

Backups of the edited files: `~/docker/stacks.sh.bak-20261207`, `~/docker/caddy/Caddyfile.bak-20261207`, `~/docker/homepage/config_a/services.yaml.bak-20261207`, `~/docker/homepage/config_b/services.yaml.bak-20261207`.

## Leftovers

Kept on purpose:
- the `~/docker/invidious/` folder (compose file, `.env` with the HMAC and companion keys, `config/sql`, `docker/init-invidious-db.sh`)
- the named volume `invidious_postgresdata`, which holds the accounts and subscriptions. It's in `/var/lib/docker/volumes`, outside `~/docker`, so **no backup has it**. Deleting it loses them for good.
- the named volume `invidious_companioncache`
- the unit files `/etc/systemd/system/invidous-restart.{timer,service}`, disabled

To bring it back: uncomment `invidious` in `stacks.sh`, restore the route and tiles from the `.bak-20261207` files (`cat` the Caddyfile backup into place, then reload Caddy), run `sudo docker compose up -d` in the folder (it pulls the images again), and `sudo systemctl enable --now invidous-restart.timer`. The database user and password must still come from the same `.env` variables as `INVIDIOUS_CONFIG` ([2026-09-23](../incidents/2026-09-23-invidious-database-login-failed.md)).

## Runbooks

- [A compose or `.env` change didn't take effect](../runbooks/compose-change-didnt-take-effect.md)

## Incidents

- [2026-09-23: database login failed](../incidents/2026-09-23-invidious-database-login-failed.md)
