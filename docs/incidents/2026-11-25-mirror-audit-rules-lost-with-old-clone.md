# The Mirror's 2026-11-10 audit rules were lost with the old clone

- **Date:** 2026-11-25 (found, from a session note), resolved 2026-12-19
- **Status:** resolved
- **Service:** none (the Mirror's rule files, `.claude/skills/homelab-mirror/`)
- **Runbook:** none, a one-off

## Symptom

The rule files in this clone (`map.txt`, `cuts.txt` and the others) were the 2026-11-06 versions. A Mirror build from them passed the leak check, but it undid the 2026-11-10 audit. The published Mirror's last commit, `895446a` (2026-11-11), had no twin in the build.

## Cause

The 2026-11-10 audit's rule changes had been committed only in the old clone, and `895446a` was built from that commit. This clone was made fresh from Gitea on 2026-11-14, without it. The audit mark and the open findings were lost with the old clone too, because `.scratch/mirror-audit/` is gitignored. The leak check can't catch a loss like this: it checks the build against whatever rules it is given.

## Fix

Rules were added back until the first 58 published commits rebuilt with their hashes (`5d58482`). Rules followed for the pages written since 2026-11-26 (`30f6ad2`). A full audit came next (`.scratch/mirror-audit/2026-12-19.md`, verified 2026-12-19). It found 25 blocking findings, in pages since 2026-11-26 that the rules had missed and in one line the rebuild itself added. Each one was fixed or accepted (`a0524fd`, `hidden.md`). The verdict is safe to push, and `refs/audited/main` is at the checkout's `501eece`. Only `895446a` is replaced, so the push needs `--force-with-lease`.

A Mirror publish is only safe from a Playbook commit that is on Gitea. `mirror.py` doesn't check this yet.

Since 2026-12-23 the audit mark and the open findings are in the Playbook too: `.claude/skills/homelab-mirror/audited.txt` holds each target's audited commit, which `audit.py mark` writes in place of the local `refs/audited/<target>`, and `open.md` holds the findings left for later. Both are private files of the Mirror. Only the audit reports stay in `.scratch/audit/`.
