# Maloja

```
Status:     retired 2026-09-24 (→ Last.fm through Navidrome)
Host:       homelab
Config:     ~/docker/maloja/ (left in place)
```

## Why retired

It was set up on 2026-09-24 as a self-hosted scrobble server for Navidrome. The same evening the user wanted Koito instead, and Koito was never set up. Navidrome now scrobbles to Last.fm.

## Leftovers

Kept on purpose:
- the `~/docker/maloja/` folder
- the `music` Docker network, which only Navidrome is on now

Navidrome's ListenBrainz setting pointed at `http://maloja:42010/…` until 2026-12-13, when it was turned off (see the [Navidrome page](navidrome.md#how-its-set-up)). No account was still linked to it.
