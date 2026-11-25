# A restic `forget` ran after its backup copy had failed

- **Date:** 2026-11-24
- **Status:** resolved
- **Service:** Restic backup
- **Runbook:** [The nightly backup failed](../runbooks/backup-failed.md) (its "Backup disk 85% full" fix covers freeing space safely)
- **Source:** verified on homelab, 2026-11-24 (`~/followup49-forget.txt`, `~/followup49-fetch-snapshots.txt`, `~/followup49-prune.txt`).

## Symptom

During follow-up 49, a paste block was meant to forget the 9 oldest combined snapshots (2026-10-11 to 10-31). It was meant to copy their snapshot files first, so the forget could be undone until data was pruned. Every `cp` failed with `cannot stat '/mnt/backup-hdd/restic-repo/snapshots/8ea4ac70*': No such file or directory`, and the copy count was `0`. The block went on anyway, and `forget` deleted all 9 snapshot files. After that, the local disk held no copy of them.

## Cause

Two mistakes in the block:

1. **The glob was expanded by the wrong user.** In `sudo cp -p …/snapshots/$i* $B/`, it's the shell running as `alice` that expands `*`, before `sudo` runs. That user can't read the root-owned repo, so the glob matched nothing and stayed literal. `sudo cp` then looked for a file actually named `8ea4ac70*`. A glob into a root-only folder has to be expanded by root: `sudo sh -c 'cp -p …/snapshots/'"$i"'* '"$B"'/'`, or `sudo find … -name "$i*" -exec cp -p {} $B/ \;`.
2. **The destructive step didn't depend on the backup succeeding.** The block printed the copy count, but nothing stopped `forget` from running when the count was `0` instead of `9`. A destructive command after a backup needs a guard, such as `[ "$(sudo ls $B | wc -l)" -eq 9 ] || { echo "STOP: backup incomplete"; exit 1; }`.

## Why it didn't cost anything

The B2 mirror still had all 9 snapshot files. `rclone sync` only deletes them there in the next nightly run, after `restic check` passes. `rclone copy` fetched them into `~/snapshots-bak-20261124/`, and each file's SHA-256 matched its name (a restic snapshot file is named after the hash of its content). With that copy, the forget could be undone again.

Without B2, or if this had happened after the nightly sync, the snapshots would have been lost for good. Their data would have gone at the next prune, along with the October restore points.

## Fix

The forget was kept, as planned. `restic prune` ran as the transient unit `prune-20261124` and freed 21.6 GiB (backup disk 613 → 592 GB, 71% → 68%). `restic check` found no errors, and then the copied snapshot files were deleted, since they pointed at pruned data. Snapshot `065ab845` (2026-11-01) is kept as the last combined snapshot.

## Lessons

- **Be a lot more careful with any command when nothing could restore the data.** Before a delete, a `forget` or an overwrite, check that a copy really exists and is readable, or that another one does (B2 here), before the change runs. If there's no copy and no way to restore, stop and make one first. Don't count on an undo that hasn't been checked.
- In a paste block, make the destructive step conditional on its backup: guard it with a test that stops the block, not just a count to read afterwards.
- Run `sudo` globs into root-only folders inside `sudo sh -c '…'`.
