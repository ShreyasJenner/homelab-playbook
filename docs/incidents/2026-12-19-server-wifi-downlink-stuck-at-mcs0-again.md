# A flood of ntfy alerts: the router sent to the server at 7.3 Mbit/s again

- **Date:** 2026-12-19
- **Status:** resolved (the trigger is still unknown, as on 2026-10-30)
- **Service:** homelab's Wi-Fi link; seen as a stream of [Uptime Kuma](../services/uptime-kuma.md) and `wifi-rate-check` alerts through [ntfy](../services/ntfy.md), and slow typing over SSH
- **Runbook:** [The server's Wi-Fi downlink is stuck at a low rate](../runbooks/server-wifi-downlink-stuck-low.md); [An Uptime Kuma alert is wrong or didn't arrive](../runbooks/uptime-kuma-alert-wrong-or-missing.md) (section C)

## Symptom

The user saw ntfy alerts arriving without a break from 03:25 PST onward. At about 10:00, typing over SSH lagged.

ntfy's cache, from 03:00 to 10:00:

| Count | First | Last | Title |
|---|---|---|---|
| 7 | 03:25:01 | 09:25:13 | homelab Wi-Fi slow |
| 8 / 7 | 09:19:19 | 09:59:17 | Homelab Up / Down |
| 7 / 4 | 09:19:26 | 09:58:34 | Healthcheck Up / Down |
| 2 / 1 | 09:23:42 | 09:58:30 | Telegraph Up / Down |

After 09:19, Kuma sent a Down/Up pair every few minutes. The Down messages said `getaddrinfo EAI_AGAIN hc-ping.com` (Healthcheck) or `… telegraph.example.com` (Telegraph). For each one, the group monitor "Homelab" also sent `Child monitors down: …` and then `All children up and running`.

## Cause

**The router was sending to the server at the lowest Wi-Fi 6 rate again**, as on [2026-10-30](2026-10-30-server-wifi-downlink-stuck-at-mcs0.md). At 10:03, before the fix:

```
rx bitrate: 7.3 MBit/s HE-MCS 0 HE-NSS 1      (router → server)
tx bitrate: 1200.9 MBit/s 80MHz HE-MCS 11 HE-NSS 2
signal: -33 dBm    rx drop misc: 28023    connected time: 360873 seconds
```

- Ping to the router: average 71.065 ms (min 56.979).
- `dig @8.8.8.8 hc-ping.com` took 2482 msec, and `@198.51.100.1` timed out.
- 351 KiB/s was coming in, about the same load as on 2026-10-30 (345 KiB/s). What it was isn't known.

**When it started:** `wifi-rate-check` read `rx 7 Mbit/s` 93 times in a row by 10:00:09. It reads every 5 minutes, so the rate had been low since about 02:20. The association was 4 days 4 hours old (since about 2026-12-15 05:50), so the rate fell partway through a connection, not when it was made.

**Why two streams of alerts:**
1. `wifi-rate-check` alerts on the 2nd low reading, then repeats every hour. The 03:25–09:25 alerts are those repeats. The first alert was probably at about 02:25, before the window queried.
2. The Kuma flapping began only at 09:19, probably when the downloads started filling the slow link. The queue toward the server delayed DNS replies past Kuma's lookup timeout. Only two monitors look up a name, Healthcheck (`hc-ping.com`) and Telegraph (`telegraph.example.com`), so only those two flapped. The `localhost` monitors stayed green. Each lookup failure became a Down/Up pair, and the "Homelab" group doubled every pair.

**Some of Kuma's alerts were lost.** Kuma logged `Cannot send notification to Kuma Alert … getaddrinfo EAI_AGAIN ntfyhub.example.com` three times (09:42:48, 09:52:37 and 09:57:44 PST). "Kuma Alert" publishes to the public name, so its alerts depend on DNS (follow-up 134). That's why the cache has fewer Healthcheck Downs than Ups.

## Ruled out, and how

| Hypothesis | Probe | Result |
|---|---|---|
| Kuma resending a long-standing Down | Kuma's log | `Resend Interval: 0` on every failing monitor, and every Down was followed by an Up |
| Ani-Sync repeating an error | `anisync-alert` journal | every run `0 line(s)` |
| LRCGET's hourly fetch failing | `lrcget-fetch` journal | `nothing new (438 tracks without lyrics, all tried before)`, no failure alert |
| Last night's backup leaving a stack down | restic journal; `docker ps -a` | `Backup finished (exit 0)` at 02:39:18; no container exited, restarting or unhealthy |
| MagicDNS failing | `dig @100.100.100.100` | `SERVFAIL` in 0 msec, before and after the fix: the known follow-up 36, so not this |
| The router or the internet | the same probes after the reconnect | everything normal at once (below) |

## Fix (run on homelab, 2026-12-19, 10:03:54 PST)

Reconnected Wi-Fi, as on 2026-10-30:

```bash
sudo -v; sudo nohup sh -c 'nmcli connection down HomeWiFi; sleep 3; nmcli connection up HomeWiFi' >/dev/null 2>&1 &
```

Nothing to undo.

## Verified (2026-12-19)

83 seconds after the reconnect:
- `rx bitrate: 1200.9 MBit/s 80MHz HE-MCS 11 HE-NSS 2`, signal `-34 dBm`, `rx drop misc: 50`.
- Ping to the router averaged 1.755 ms (was 71.065).
- `dig @8.8.8.8` and `@198.51.100.1` both answered in 11 msec (they had taken 2482 msec and timed out).
- Downlink 34 KiB/s.
- The phone got `wifi-rate-check`'s "back to normal" alert at 1200 Mbit/s (user).
- Kuma stopped flapping after the reconnect (user).

## Found on the way

- "Kuma Alert" publishes to `ntfyhub.example.com`, so a DNS failure on the server silences Kuma's alerts. Kuma is on the host network, so it could use `http://localhost:10230` the way the host's own alert scripts do (follow-up 134).
- The "Homelab" group monitor isn't empty any more, as the Uptime Kuma page had said. It contains at least Healthcheck and Telegraph, and it has its own alert, so every child alert comes twice (follow-up 135).
- `wifi-rate-check` only alerts. It spotted this fault at 02:25, but nothing was fixed until the user acted almost eight hours later (follow-up 136: reconnect automatically).
- Kuma's log timestamps are in `+05:30`, while the host and ntfy use PST (`Etc/UTC`). Convert before you line them up.
