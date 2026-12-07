# A restic seed run left a stale lock after the SSH session closed

- **Date:** 2026-11-15
- **Status:** resolved
- **Service:** Restic backup
- **Runbook:** [The nightly backup failed](../runbooks/backup-failed.md)
- **Source:** verified on homelab, 2026-11-15 (`~/fu6-seed-*.txt`, `~/fu6-unlock.txt`, all deleted on 2026-12-07).

## Symptom

After `backup/vns` and `media/games/saves` were added (follow-up 6), the new path set was seeded by hand: `restic backup … --parent ddc07178 2>&1 | tail -6`, run in the foreground inside a `{ … } | tee` block. The SSH session closed while it ran. Restic kept running, but its output was lost: `~/fu6-seed.txt` stayed empty, and no `tail` or `tee` was left. When it had finished, `restic list locks` still showed a lock (`9f54ab26…`), with no restic process running.

## Cause

When the session closed, the processes reading restic's output (`tail`, `tee`) died, and restic didn't. Restic saved the snapshot (`1869c220`, parent `ddc07178`, all eight paths), then wrote its summary into the broken pipe. That killed it before it released its lock. A stale lock would have stopped the 02:30 run's `forget --prune`, which needs an exclusive lock.

## Ruled out

- **A lost snapshot:** `restic snapshots --tag media` listed `1869c220` from 10:25, and its stored summary showed the parent and paths.
- **A second process holding the lock:** `pgrep -x restic` printed nothing before `unlock` ran.

## Fix

`restic unlock` ("successfully removed 1 locks"), and then `list locks` printed nothing. From now on, a long restic run by hand goes in a transient unit (`sudo systemd-run --unit=<name> …`). Its output then goes to the journal and doesn't depend on the session. See the [Restic page](../services/restic.md).
