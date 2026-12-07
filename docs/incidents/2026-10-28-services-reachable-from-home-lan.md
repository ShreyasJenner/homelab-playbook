# Tailnet-only services are reachable from the home LAN

- **Date:** found 2026-10-28
- **Status:** open
- **Service:** every service whose container publishes on `0.0.0.0` (most of them; Vaultwarden binds `127.0.0.1` and is not affected, as did invidious-companion until Invidious was retired)
- **Runbook:** none

## Symptom

With Tailscale turned off, a device on the home Wi-Fi can open services directly at `http://198.51.100.10:<port>`, bypassing Caddy and Tailscale. Their intended Exposure is tailnet-only, which per the glossary excludes the home LAN.

Ports recorded so far (2026-10-28; all published on `0.0.0.0` and `[::]`):

| Port | Service | Tested from the LAN | Authentication |
|---|---|---|---|
| `4710` | Grafana | loads; **fixed 2026-11-03** (`127.0.0.1`) | Grafana login |
| `10230` | ntfy | loads | `deny-all` for anonymous |
| `9090` | Prometheus | **fixed 2026-11-03**: refused from the phone with Tailscale off | **none** |
| `3517` | Loki | **fixed 2026-11-03** (`127.0.0.1`) | **none** |
| `8186` | cAdvisor | **fixed 2026-11-03** (`127.0.0.1`) | **none** |
| `12761` | Alloy UI | **fixed 2026-11-03** (`127.0.0.1`) | **none** |
| `8310`, `8312` | Gitea web and **SSH** | not tested | Gitea login, SSH keys |
| `9418` | Memos | not tested | Memos login |
| `6301`, `6302` | Mindwtr app and cloud | not tested | |
| `5006` | Actual Budget | not tested | Actual login |
| `3000` | Invidious | not tested; **closed 2026-12-07** (Invidious retired) | |

Not affected: host-network services behind ufw (Caddy, Uptime Kuma `3001` (tested: times out), Homepage `9640`/`9641` (tested)), and services bound to `127.0.0.1` (Vaultwarden; invidious-companion until 2026-12-07). Redlib's `8943`/`8941` were published on `0.0.0.0` too, and closed on 2026-12-07 when it was retired. The monitoring stack (Grafana plus the four ports with no authentication) is fixed: since 2026-11-03 every one of its ports binds `127.0.0.1` ([monitoring stack](../services/monitoring.md), follow-up 10, done). Caddy and Homepage still reach Grafana on `localhost`.

## Cause (probable)

Ports published by Docker get Docker's own iptables rules, which apply before ufw's. So ufw's `deny (incoming)` doesn't cover them. Caddy runs in host network mode, isn't published by Docker, and is filtered correctly (`443/tcp on tailscale0` only).

## Fix (partly applied: the monitoring stack on 2026-11-03; the rest is follow-up 4)

Bind each published port to loopback (`"127.0.0.1:<host>:<container>"` in each compose file), so Caddy, which reaches services on `localhost`, is the only way in. Exceptions to check before changing anything:

- ~~**Nextcloud `8080` and Euro-Office `9917`**: they call each other on the LAN IP.~~ No longer an exception since 2026-11-18. They call each other on the `office` Docker network (follow-up 37), and Funnel and Caddy reach them on `localhost`, so both ports can bind `127.0.0.1` like the rest.
- ~~**Jellyfin `7359/udp`** (client discovery on the LAN)~~: no longer an exception. The discovery port (published as `7461/udp` by mistake) was removed on 2026-11-24 (follow-up 24), so Jellyfin publishes only `8167/tcp`. Check anything else that's meant to be found on the LAN.
