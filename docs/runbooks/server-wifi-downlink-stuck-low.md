# The server's Wi-Fi downlink is stuck at a low rate

homelab is on Wi-Fi only ([host page, Network](../hosts/homelab.md#network)). Twice now, the router has dropped its rate toward the server to 7.3 Mbit/s (HE-MCS 0) and kept it there while the server's own sending rate stayed at 1200 Mbit/s. On an idle link nothing seems wrong. Once a few hundred KiB/s of traffic come in, every packet toward the server waits 60–70 ms behind them: DNS replies, SSH keystrokes, web requests.

## Symptom

Any of these, often together:
- ntfy alerts titled **"homelab Wi-Fi slow"**, repeating every hour. `wifi-rate-check` sends the first one after two low readings, about 10 minutes in.
- **Uptime Kuma flapping**: Down/Up pairs every few minutes for **Healthcheck** and **Telegraph**, the monitors that look up a name, each with a "Homelab" group pair too. The error is `getaddrinfo EAI_AGAIN <name>` or `ENOTFOUND`, while the `localhost` monitors stay green.
- Typing over SSH lags, and logins take about 10 s.
- Web UIs are slow or time out: Kavita, `git pull` from Gitea. The phone and the laptop are affected the same way.

## Check

On homelab, read-only:

```bash
mkdir -p ~/paste-out; {
echo '--- link'; iw dev wlp130s0 link | grep -E 'signal|rx bitrate|tx bitrate'; iw dev wlp130s0 station dump | grep -E 'connected time|rx drop misc'
echo '--- router ping'; ping -c 10 -q 198.51.100.1 | tail -2
echo '--- DNS'; for s in 8.8.8.8 198.51.100.1; do echo "@$s"; dig +tries=1 +time=3 @"$s" hc-ping.com | grep -E 'status|Query time|timed out'; done
echo '--- downlink load over 5 s'; a=$(cat /sys/class/net/wlp130s0/statistics/rx_bytes); sleep 5; b=$(cat /sys/class/net/wlp130s0/statistics/rx_bytes); echo "$(( (b-a)/5/1024 )) KiB/s in"
echo '--- low readings so far'; sudo journalctl -u wifi-rate-check.service -o short-iso --no-pager | grep 'rx ' | tail -3
} 2>&1 | tee ~/paste-out/wifi-downlink-check.txt
```

On a healthy link: both bitrates are 960–1200 Mbit/s, the router ping is about 2 ms, and DNS answers in about 10–15 msec. `dig @100.100.100.100` answers `SERVFAIL` even when everything is healthy (follow-up 36), so it tells nothing here.

## Likely causes

| What the check shows | Cause |
|---|---|
| `rx bitrate` under about 50 Mbit/s (HE-MCS 0–2), `tx bitrate` high, router ping in the tens of ms, slow or timed-out DNS | **The downlink is stuck low.** The router's rate control, very strong signal (`-33 dBm`) or the `rtw89_8852be` driver; which of them isn't known |
| `rx bitrate` low but the ping about 2 ms | Stuck low, but no heavy traffic yet. Fix it anyway: the first heavy transfer will make everything slow |
| Both rates fine, the ping fine, but DNS slow or failing | Not the Wi-Fi. See [Names don't resolve](names-dont-resolve.md) |
| Both rates fine and the ping fine, but everything freezes for about a minute | Not the network. See [homelab freezes for about a minute](server-freezes-for-a-minute.md) |

A speed cap or turning Wi-Fi power save off doesn't help (both tried on 2026-10-30).

## Fix

Reconnect Wi-Fi. This resets the rate negotiation with the router:

```bash
mkdir -p ~/paste-out; { sudo -v; sudo nohup sh -c 'nmcli connection down HomeWiFi; sleep 3; nmcli connection up HomeWiFi' >/dev/null 2>&1 & sleep 1; echo "$(date) reconnecting; SSH drops for about 30 s"; } 2>&1 | tee ~/paste-out/wifi-reconnect.txt
```

`sudo -v` comes first so the password prompt isn't in the background. SSH drops for about 30 s, and every service is unreachable for that time. The LAN address can come back different, but nothing has depended on it since 2026-11-18. No file changes, so there's nothing to undo.

**Check:** run the Check block again. `rx bitrate` should be about 1200 Mbit/s, and `connected time` a few seconds. Within 5 minutes the phone gets `wifi-rate-check`'s "back to normal", and Kuma stops flapping.

## Related incidents

- [2026-10-30: everything slow under heavy traffic](../incidents/2026-10-30-server-wifi-downlink-stuck-at-mcs0.md)
- [2026-12-19: a flood of ntfy alerts](../incidents/2026-12-19-server-wifi-downlink-stuck-at-mcs0-again.md)
