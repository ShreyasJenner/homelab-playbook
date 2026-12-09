# Memos

```
Status:     live (since 2026-10-21)
Host:       homelab
Exposure:   tailnet-only (intended); 9418 is published on 0.0.0.0, so also reachable from the home LAN
URL:        https://journal.example.com (health: /healthz)
Config:     ~/docker/memos/ (docker-compose.yml; .env: LOCAL_PORT=9418, DRIVER, TZ; data/ → /var/opt/memos)
Depends on: Caddy
Per-User:   no; accounts alice (ADMIN) and ShreyasJenner (USER)
Verified:   2026-12-08 (version and migration); the rest 2026-10-28
```

## What it's for

A quick journal: timestamped notes, browsable by day.

## Why this one

The needs were an automatic timestamp on every entry and a way to see one day's entries. Memos stamps each memo and has a calendar heatmap; clicking a day shows that day. Also considered: jrnl (CLI only), Journiv, Joplin, TriliumNext, Obsidian/Logseq and Nextcloud Notes (no per-day view).

## How it's set up

- Image `neosmemo/memos:stable` (26.11.3 since 2026-12-08; 0.31.0 before), port `9418 → 5230`. Memos switched to date-based versions with 26.10.0. The update from v0.31.0 migrated the schema from 0.31.8 to 26.11.1 on first start (`migrationsApplied=2`, follow-up 101). The copy from before, taken with Memos stopped, is `~/docker/memos/data.bak-20261208`. Roll back: stop it, put that copy back as `data/`, and pin `neosmemo/memos:0.31.0`.
- **Read the release notes before an update.** 26.10.0 and 26.11.1 changed the API and the database. 26.11.1 says to back up first and start one instance alone. 26.10.0 moved Export to admins only (Settings), and RSS was removed in v0.31.0.
- **`MEMOS_PORT=5230`.** An app's own port setting is the port *inside* the container, so it must match the right-hand side of `ports:` ([2026-10-21](../incidents/2026-10-21-memos-connection-reset-port-mismatch.md)).
- `MEMOS_DRIVER=sqlite`. Data: `~/docker/memos/data` (`memos_prod.db` plus WAL files), owned by uid 10001. Attachments are stored on the local file system.
- **Hardening:** access mode private; in Settings → System, everything is off (no sign-ups, no public visibility). Memos has no 2FA, so it must stay off Funnel.
- Health: `/healthz` (not `/health`).
- The per-user "Export" ZIP isn't a full backup. The restic copy of `data/` is.

## Gaps

- Uptime Kuma doesn't monitor Memos.

## Runbooks

- [Connection reset after choosing or changing a port](../runbooks/connection-reset-after-port-change.md)

## Incidents

- [2026-10-21: connection reset from a port mismatch](../incidents/2026-10-21-memos-connection-reset-port-mismatch.md)
