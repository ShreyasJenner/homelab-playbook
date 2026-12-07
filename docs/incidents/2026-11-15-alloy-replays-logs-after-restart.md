# Alloy re-sent whole container logs after every stop/start

- **Date:** 2026-11-15 (happening since at least 2026-10-28, probably since Alloy was set up on 2026-08-29)
- **Status:** resolved 2026-11-15 (the 2026-11-16 nightly run is the last confirmation)
- **Service:** [Monitoring stack](../services/monitoring.md) (Alloy, Loki)
- **Runbook:** none (the cause is fixed, not a recurring fault). Check script: [`loki-storage-check.sh`](../runbooks/loki-storage-check.sh)
- **Source:** verified on homelab, 2026-11-15 (`~/fu15-precheck.txt`, `~/fu15-step2.txt` to `~/fu15-step5.txt`, all deleted on 2026-12-07). Follow-up 15.

## Symptom

After every `docker compose stop`/`start` (the nightly backup, or a manual run), Alloy logged dozens of `final error sending batch, no retries left, dropping data`: about 41 a day on 2026-10-28, and 85 in the hour after the 07:44 start on 2026-11-15. Every one was an HTTP 400 from Loki:

- **`timestamp too old`**: lines more than a week old (Loki's limit). On 2026-11-15: jellyfin 23, invidious-companion 5, invidious 4, euro-office 1, and memos lines from 2026-10-21.
- **`entry too far behind`** (46): lines newer than a week, but older than what Loki already held for that stream.

No new logs were lost, so it was noise. But on every restart Alloy re-read each container's whole retained log.

## Cause

`loki.source.docker` stores one read position per target, and the key is the container ID **plus every discovery label**. `discovery.relabel "containers"` only added a `container` label and passed everything else through, including `__address__` (the container's IP and port) and the `__meta_docker_network_*` and `__meta_docker_port_*` labels.

`docker compose stop`/`start` gives a container a new IP on its network. The key changes, Alloy finds no position under it, and it reads the log again from the start (`since=0`). The positions file showed it: 67 entries for 38 containers. Alloy itself had entries at `172.20.0.2`, `.3`, `.6` and `.7`, and Grafana at five addresses. A container with several published ports or networks got a key for each one.

The 2026-10-28 incident's guess was wrong: that the positions were lost because there was no `--storage.path`. They lived in `/data-alloy/` on the container's writable layer, the default relative path once compose's `command:` had replaced the image's `--storage.path`. A stop/start keeps that layer, and the positions were still there. They just didn't match the new keys.

## Fix

In `~/docker/monitoring/alloy/config.alloy`, two rules in `discovery.relabel "containers"`, after the `container` rule:

```alloy
  rule {
    target_label = "__address__"
    replacement  = "docker"
  }

  rule {
    action = "labeldrop"
    regex  = "__meta_docker_(network|port)_.*"
  }
```

The key now depends only on the container ID, name and compose labels, which change only when a container is recreated (with a fresh log, so reading from the start is right then).

In the same change, compose got `--storage.path=/var/lib/alloy/data` and the bind mount `./alloy/data:/var/lib/alloy/data`, so the positions also survive a recreate of Alloy, for example when `stacks.sh update` pulls a new `latest`. Backups: `docker-compose.yml.bak-20261115` and `alloy/config.alloy.bak-20261115`.

Checked the same day:
- `alloy fmt` passed.
- The new positions file had 38 entries for 38 running containers, none with a container IP.
- Loki received 1,356 lines in the next minute.
- After a stop/start of node-exporter, it still had exactly one entry.
- Recreating 22 containers in 15 stacks right afterwards caused 0 rejected batches.

Still to confirm: after the 2026-11-16 02:30 backup, `sudo docker logs alloy --since 6h 2>&1 | grep -c 'no retries left'` should be about 0.

## Lesson

A position key built from discovery labels is only as stable as the most volatile label. Check what's in the positions file before blaming lost state.
