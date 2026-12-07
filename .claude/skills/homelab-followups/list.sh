#!/usr/bin/env bash
# List follow-ups from FOLLOWUPS.md: the open ones in HOWTO.md's priority order (default), the done ones, or both.
# Usage: bash .claude/skills/homelab-followups/list.sh [open|done|all]
# Open: grouped by HOWTO.md section; open ones with no HOWTO.md section come last.
# Done: in number order, with the date it was done. "Not an issue" and "retired" items count as done.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mode=${1:-open}
case $mode in
  open|done|all) ;;
  *) echo "usage: $0 [open|done|all]" >&2; exit 2 ;;
esac
# Portable to Linux (mawk or gawk) and Git Bash on Windows (gawk): POSIX awk only, byte semantics
# everywhere, and CRLF stripped, since a Windows checkout with core.autocrlf has CRLF files.
export LC_ALL=C

awk -v mode="$mode" -v width=100 '
# Cut at width bytes, then drop trailing non-ASCII bytes so no UTF-8 character is split.
function shorten(s) {
  if (length(s) <= width) return s
  s = substr(s, 1, width - 1); sub(/[^ -~]+$/, "", s)
  return s "…"
}

{ sub(/\r$/, "") }

# Pass 1: HOWTO.md. "## N. Section" headings and "**N." / "**N/M." item leads, skipping code blocks.
FNR == 1 { file++ }
file == 1 {
  if ($0 ~ /^```/) { fence = !fence; next }
  if (fence) next
  if ($0 ~ /^## /) { s = $0; sub(/^## +([0-9]+\. +)?/, "", s); secname[++nsec] = s; next }
  if (match($0, /^\*\*[0-9]+(\/[0-9]+)*\./)) {
    k = split(substr($0, 3, RLENGTH - 3), a, "/")
    for (i = 1; i <= k; i++) if (!((a[i] + 0) in rank)) { rank[a[i] + 0] = ++nrank; sec[a[i] + 0] = nsec }
  }
  next
}

# Pass 2: FOLLOWUPS.md. One item per "N. " line; its first line carries the title and the status.
match($0, /^[0-9]+\. /) {
  n = substr($0, 1, RLENGTH - 2) + 0
  body = substr($0, RLENGTH + 1)
  ids[++nid] = n

  status[n] = "open"
  if (body ~ /^~~[^~]+~~: *(\*\*)?[Dd]one/ || body ~ /\*\*Done \(/) status[n] = "done"
  else if (body ~ /^~~[^~]+~~: *not an issue/) status[n] = "not an issue"
  else if (body ~ /^~~[^~]+~~: *(\*\*)?[Rr]etired/) status[n] = "retired"

  # Date done: the last "done (YYYY-MM-DD" or "retired (YYYY-MM-DD", else the first date on the line.
  d = ""; rest = body
  while (match(rest, /([Dd]one|[Rr]etired) \([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) {
    d = substr(rest, RSTART + RLENGTH - 10, 10); rest = substr(rest, RSTART + RLENGTH)
  }
  if (d == "" && match(body, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) d = substr(body, RSTART, 10)
  date[n] = d == "" ? "-" : d

  # Title: the struck-through text, else the leading bold text, else the first sentence.
  if (match(body, /^~~[^~]+~~/)) t = substr(body, 3, RLENGTH - 4)
  else {
    t = body; sub(/^\*\*Done \([^)]*\):\*\* */, "", t)
    if (match(t, /^\*\*[^*]+\*\*/)) t = substr(t, 3, RLENGTH - 4)
    else if ((p = index(t, ". ")) > 0) t = substr(t, 1, p)
  }
  gsub(/\*\*/, "", t); sub(/\.$/, "", t)
  t = toupper(substr(t, 1, 1)) substr(t, 2)
  tag = ""
  if (status[n] == "open") {
    if (body ~ /No longer needed/) tag = " [no longer needed]"
    else if (body ~ /\*\*Blocked/) tag = " [blocked]"
  }
  if (status[n] == "not an issue") tag = " (not an issue)"
  if (status[n] == "retired") tag = " (retired)"
  title[n] = t; tagof[n] = tag
}

END {
  for (i = 1; i <= nid; i++) if (status[ids[i]] == "open") nopen++; else ndone++

  if (mode == "open" || mode == "all") {
    printf "Open follow-ups (%d), in HOWTO.md priority order:\n", nopen
    for (n in rank) byrank[rank[n]] = n
    last = -1
    for (r = 1; r <= nrank; r++) {
      n = byrank[r]
      if (!(n in status) || status[n] != "open") continue
      if (sec[n] != last) { printf "\n%s\n", sec[n] ? secname[sec[n]] : "(before any section)"; last = sec[n] }
      printf "  %3d  %s%s\n", n, shorten(title[n]), tagof[n]
    }
    head = 0
    for (i = 1; i <= nid; i++) {
      n = ids[i]
      if (status[n] != "open" || (n in rank)) continue
      if (!head++) printf "\nNot in HOWTO.md (no drafted commands)\n"
      printf "  %3d  %s%s\n", n, shorten(title[n]), tagof[n]
    }
  }

  if (mode == "all") print ""

  if (mode == "done" || mode == "all") {
    printf "Done follow-ups (%d):\n\n", ndone
    for (i = 1; i <= nid; i++) {
      n = ids[i]
      if (status[n] == "open") continue
      printf "  %3d  %-10s  %s%s\n", n, date[n], shorten(title[n]), tagof[n]
    }
  }
}
' "$here/HOWTO.md" "$here/FOLLOWUPS.md"
