# Redlib

```
Status:     retired 2026-12-07 (→ none)
Host:       homelab
Config:     ~/docker/redlib/ (left in place)
```

## Why retired

Reddit had refused Redlib's requests from the home IP since 2026-10-30 ([incident](../incidents/2026-10-30-redlib-reddit-blocks-home-ip.md)), so neither instance worked. Before that, it had needed a locally built image since 2026-09-24, because the published one failed.

## What replaced it

Nothing.

## How it was removed (2026-12-07)

- `docker compose down` removed `redlib-shreyas`, `redlib-bob` and the `redlib_default` network. Ports `8943` and `8941` are closed.
- `redlib` is commented out in `DEFAULT_STACKS` in `~/docker/stacks.sh`, so `stacks.sh update` doesn't start it again.
- The [Caddy](caddy.md) routes `rla` and `rlb` were deleted, so those names now fall into the `abort`.
- The [Homepage](homepage.md) tiles were deleted: Redlib (rla) in `config_a`, Redlib (rlb) in `config_b`.
- The image `redlib-local:latest` was deleted.

Backups: `~/docker/stacks.sh.bak-20261207`, `~/docker/caddy/Caddyfile.bak-20261207`, `~/docker/homepage/config_a/services.yaml.bak-20261207`, `~/docker/homepage/config_b/services.yaml.bak-20261207`.

## Leftovers

Kept on purpose: the `~/docker/redlib/` folder, which holds the compose file (with its upstream build context) and one `.env` per instance.

To bring it back: uncomment `redlib` in `stacks.sh`, restore the routes and tiles from the `.bak-20261207` files (`cat` the Caddyfile backup into place, since Caddy may mount the file itself, then reload Caddy), and run `sudo docker compose build && sudo docker compose up -d` in the folder.

## Runbooks

- [Redlib is broken or won't update](../runbooks/redlib-broken-or-wont-update.md)

## Incidents

- [2026-09-24: OAuth client error with the published image](../incidents/2026-09-24-redlib-oauth-client-error.md)
- [2026-10-30: Reddit refuses the home IP](../incidents/2026-10-30-redlib-reddit-blocks-home-ip.md) (resolved by the retirement)
