# Euro-Office

```
Status:     live (since 2026-08-24)
Host:       homelab
Exposure:   public (Funnel :8443 → http://localhost:9917); no Caddy route
URL:        https://homelab.tail0000.ts.net:8443/
Config:     ~/docker/euro-office/ (docker-compose.yml; ./data bind; named volumes for config and logs)
            Nextcloud side: the `eurooffice` app's settings ("Nextcloud Office" in Admin settings)
Depends on: Nextcloud (eurooffice connector 11.0.6); Funnel :8443; the `office` Docker network
            (shared with Nextcloud); a JWT secret shared with Nextcloud
Per-User:   no
Verified:   2026-11-18 (internal addresses on the `office` network; end-to-end check green; a save lands)
```

## What it's for

In-browser editing of the Office documents stored in [Nextcloud](nextcloud.md), including through public share links and the Nextcloud iOS app.

## Why this one

It's the fourth document server tried in 17 days:
1. **[Collabora](collabora.md)** (08-08 → 08-14): its rendering process died on every document open.
2. **The built-in CODE app** (08-08): its connection check always calls Nextcloud's public URL, which times out over Funnel.
3. **[ONLYOFFICE](onlyoffice.md)** (08-14 → 08-24): worked in the browser, but editing in its mobile app is paywalled.
4. **Euro-Office**: a fork of ONLYOFFICE's AGPL code (released 2026-06 by a group including Nextcloud, IONOS and Proton). It has no branded mobile app, so documents are edited through Nextcloud's app or the browser, with no paywall. Because it's the same codebase, every ONLYOFFICE lesson applies. **Mobile editing in the Nextcloud iOS app is confirmed to work.**

## How it's set up

### The address rule

**Server-to-server calls go over the `office` Docker network, by container name; only the browser uses the Funnel URL.** A container can't reliably reach its own host's Funnel URL (the request times out). So the connector has three addresses:

| Connector field (`occ` key) | Value (2026-11-18) | Direction |
|---|---|---|
| Document server address (`DocumentServerUrl`) | `https://homelab.tail0000.ts.net:8443/` | browser → Euro-Office |
| "Nextcloud Office address for internal requests from the server" (`DocumentServerInternalUrl`) | `http://euro-office/` | Nextcloud → Euro-Office |
| "Server address for internal requests from Nextcloud Office" (`StorageUrl`) | `http://nextcloud-app/` | Euro-Office → Nextcloud |
| Secret key | `<JWT_SECRET>`, the same value as the container's `JWT_SECRET` | both |

Other connector settings (2026-10-28): `verify_peer_off` false, `jwt_header` empty (the default), the demo server off, and documents open in the same tab. Default open formats are docx, xlsx, pptx, pdf, vsdx and the form formats; csv and txt are editable.

**The `office` network** (follow-up 37, done 2026-11-18). Until then both internal fields held the host's LAN address (`198.51.100.10`), which the router doesn't reserve and which can't be reserved (no router access). When it changed on 2026-09-12, document editing broke ([runbook](../runbooks/document-editing-broke-after-lan-ip-change.md)). Now:
- `office` is an external bridge network, created once with `sudo docker network create office`. Compose never removes an external network, so a `down` of either stack leaves it in place.
- Both compose files put their container on `office` as well as on the stack's own `default` network (Nextcloud needs `default` to reach its database). Nextcloud joins with the alias `nextcloud-app`, because some URL parsers reject the `_` in `nextcloud_app`. Euro-Office is reached by its container name.
- The calls use port 80 inside the containers, not the published ports. So neither call depends on a host address or on a published port, and `8080` and `9917` can bind `127.0.0.1` (follow-up 4).
- Nextcloud's `trusted_domains` has `nextcloud-app` (index 6) instead of the LAN address. Without it, Nextcloud answers Euro-Office with a 400.
- The tailnet IP (`192.0.2.10`) was the other option. It was rejected because a port bound to `127.0.0.1` isn't reachable on it, and binding to the tailnet IP fails at boot if Tailscale comes up after Docker.

How a document open works:
1. The browser opens the file in Nextcloud and loads the editor (`api.js`) from the Funnel URL. If that fails, the connector says "cannot be reached".
2. Nextcloud calls Euro-Office at `http://euro-office/` for checks and conversion.
3. Euro-Office fetches the file from `http://nextcloud-app/` and posts save callbacks there, signed with the JWT.

**Euro-Office's container log can stay empty during a document open even when everything works.** An empty log proves nothing.

### Container

From the setup chat; the final compose file was never pasted, so details are unverified, apart from the port and the `networks:` lines (added 2026-11-18):

```yaml
services:
  euro-office:
    image: ghcr.io/euro-office/documentserver:latest
    container_name: euro-office
    networks:
      default:
      office:
    restart: unless-stopped
    ports:
      - "9917:80"
    environment:
      - JWT_ENABLED=true
      - JWT_SECRET=<JWT_SECRET>
    volumes:
      - ./data:/var/lib/euro-office/documentserver
      - euro-office-logs:/var/log/euro-office/documentserver
      - euro-office-config:/etc/euro-office/documentserver
volumes:
  euro-office-logs:
  euro-office-config:
networks:
  office:
    external: true
```

The port `9917:80` is verified. Inside the image run PostgreSQL, RabbitMQ, Redis, nginx and supervisord (`docservice`, `converter`, `adminpanel`, `metrics`, `example`). The health check is `curl http://localhost:9917/healthcheck`, which returns `true`.

### Lessons from the setup (2026-08-24)

- **Don't bind-mount empty host folders over the config or log directories.** They hide the image's own files, and the container crash-loops. Use named volumes, as above.
- **`./data` must be writable by the service**, or conversions fail with `EACCES … App_Data`. Docker creates the folder as root.
- **The demo `example` service has its own JWT.** Its "document security token is not correctly formed" error is a red herring; always test from Nextcloud.
- **Only one office connector should be active.** Several at once gave "Failed to load Nextcloud Office (Collabora)".
- **A leading space in `- JWT_SECRET= value`** becomes part of the secret (an ONLYOFFICE lesson). Compare the two secrets without printing them.
- **A 403 from Nextcloud on the document fetch means a JWT mismatch; a 400 means `trusted_domains`.**
- **An ad blocker** (uBlock Origin) can stop the editor from loading with nothing in any server log.
- Euro-Office may need `ALLOW_PRIVATE_IP_ADDRESS=true` (ONLYOFFICE blocks private IPs by default). Nothing has needed it so far.

## Check it end to end

Run `bash docs/runbooks/euro-office-check.sh` on homelab. It's read-only and prints no secrets:
1. It checks that the editor's `api.js` loads from the container.
2. It checks that `:8443` has Funnel on and the right proxy target.
3. It checks that `api.js` loads from the host.
4. It walks you through opening a document on and off the tailnet. Do the off-tailnet open in a browser at the public URL (`https://homelab.tail0000.ts.net:10000`). The iOS app is logged in to `drive.example.com`, which only works on the tailnet ([2026-11-18](../incidents/2026-11-18-euro-office-check-red-from-ios-app-off-tailnet.md)).
5. It prints `VERDICT=GREEN` or `VERDICT=RED`.

## Gaps

- Uptime Kuma doesn't monitor Euro-Office. A monitor on `http://localhost:9917/healthcheck` would cover the container, but not Funnel.
- The Nextcloud connector shows "(Collabora)" in some labels. That's leftover branding, not a fault.

## Runbooks

- [A service URL returns 502 or closes the connection](../runbooks/service-url-returns-502.md)
- [Document editing broke after the host's LAN address changed](../runbooks/document-editing-broke-after-lan-ip-change.md)
- Check script: `docs/runbooks/euro-office-check.sh`

## Incidents

- [2026-09-12: document editing broke after the LAN address changed](../incidents/2026-09-12-document-editing-broke-after-lan-ip-change.md)
- [2026-10-28: Euro-Office broken after switching it to Funnel](../incidents/2026-10-28-euro-office-broken-after-funnel-switch.md)
- [2026-11-18: check RED because the iOS app was tested off the tailnet](../incidents/2026-11-18-euro-office-check-red-from-ios-app-off-tailnet.md)
