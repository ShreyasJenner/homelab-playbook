#!/bin/bash
# Sends Ani-Sync's failure lines from Jellyfin's container log to ntfy (follow-up 79).
# Run by anisync-alert.timer every 15 min; reads the log since the last run.
# SINCE=<RFC3339> overrides the start. DRY=1 prints the lines, sends nothing, and keeps the state file.
set -euo pipefail
ALERT_USERS='5554d572-56c2-413f-bc92-e17424582878'   # bob-jellyfin; comma-separated Jellyfin User IDs
STATE=/var/lib/anisync-alert/since
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
since=${SINCE:-$(cat "$STATE" 2>/dev/null || date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)}
logs=$(docker logs --since "$since" --until "$now" jellyfin 2>&1)
hits=$(printf '%s\n' "$logs" | awk -v users="$ALERT_USERS" '
  !/jellyfin_ani_sync/ { next }
  { t = $3; p = prev[t]; prev[t] = $0 }
  /Could not update anime status/ && p ~ /already watched; not updating/ { next }
  /\[(ERR|FTL)\]/ || /re-authenticate|Series not found|Could not find next season|Could not find OVA/ { print; next }
  /is not authenticated|does not exist in the plugins config/ {
    n = split(users, u, ","); for (i = 1; i <= n; i++) if (index($0, u[i])) { print; next } }')
n=$(printf '%s' "$hits" | grep -c . || true)
echo "since $since: $n line(s)"
if [ "${DRY:-0}" = 1 ]; then [ "$n" -gt 0 ] && printf '%s\n' "$hits"; exit 0; fi
if [ "$n" -gt 0 ]; then
  printf '%s\n' "$hits" | sed -E 's/ jellyfin_ani_sync\.[A-Za-z.]+:/:/' | head -5 |
    curl -fsS -m 10 -o /dev/null -H "Authorization: Bearer $NTFY_TOKEN" -H "Title: Ani-Sync: $n problem line(s)" -H "Tags: warning" --data-binary @- "http://localhost:10230/$NTFY_TOPIC"
fi
mkdir -p "${STATE%/*}"
echo "$now" > "$STATE"
