# A double-clicked Tsukihime launch kept the Omen's mapping.yaml from syncing, and the Surface's Ludusavi deleted the Omen's backup

- **Date:** 2026-12-12
- **Status:** resolved (2026-12-12)
- **Service:** [Syncthing](../services/syncthing.md) (Ludusavi, Tsukihime `tsukiweb-public`, found during follow-up 117)
- **Runbook:** [Restoring an older game save](../runbooks/restoring-an-older-game-save.md) (how to get a deleted backup back from `.stversions`)

## Symptom

After a session on the Surface at 18:16–18:18, `C:\GameSaves\ludusavi\tsukiweb-public\` held `mapping.sync-conflict-20261212-181814-CCCCCCC.yaml`. The Omen's 18:02 backup, `backup-20261213T020234Z-diff`, was gone from every device. The Surface's 18:16 session had started from the Surface's own 17:46 save, not from the Omen's 18:02 one. Nothing of value was lost: the Omen's session was a test (user).

## Cause

A chain of three things:

1. **The Omen's shortcut was clicked twice** (user), at 18:00:40 and 18:00:41 (`~\tsukiweb-session.log`). Both `ludusavi wrap` runs started the session script, and both backed up when the window closed: at 18:02:34 (`backup-20261213T020234Z-diff`) and 18:02:35 (no changes, so no new folder).
2. **The Omen's Syncthing sent the backup folder but not `mapping.yaml`.** homelab received the folder's four files at 02:02:43Z and nothing else. At 18:18:13 the Omen's own log said `tsukiweb-public\mapping.yaml … file modified but not rescanned`: its 18:02:34 change had never been scanned. The Omen stayed awake and connected throughout (no sleep event after 17:57:49), and its Syncthing reported homelab Up to Date.
3. **The Surface's Ludusavi deleted the folder its `mapping.yaml` didn't list.** The Surface received the Omen's folder at 18:02:44, but its `mapping.yaml` still listed only up to `014609Z`. The 18:16 launch restored nothing new. Between that launch and the 18:17:01 backup, the folder was deleted on the Surface. The Surface's Syncthing logged no deletion received from a peer, and homelab received the deletions in the same batch as the Surface's 18:17:01 `mapping.yaml` (02:18:11Z). Then the Surface's `mapping.yaml` reached the Omen, which now noticed its own unscanned change, and the two conflicted. The Omen's version was set aside as the conflict copy, named after the winning device, the Surface (`CCCCCCC`).

**Why `mapping.yaml` was missed:** the second backup, a second after the first, is the only difference from a normal session. A control run on the Omen at 18:25 with a single launch had `mapping.yaml` in Syncthing's database at once (local and global both `18:27:19.110`), and it reached the Surface 15 s after the backup, with its folder. The exact mechanism, such as the second run touching `mapping.yaml` during Syncthing's scan, is Unverified.

**Ruled out:**
- **The Omen slept or went offline after the session:** its System log has only `id 507` at 17:57:49 (before the session), and its backup files reached homelab at 02:02:43Z.
- **homelab dropped the Omen's `mapping.yaml`:** the Omen's own log shows the change was never scanned there, so it never left the Omen.
- **The Omen's file watcher misses Ludusavi's writes in general:** the single-launch control above synced `mapping.yaml` in 15 s (`fsWatcherEnabled True`, `fsWatcherDelayS 10`).

## Fix

- **One session at a time:** `tools/tsukiweb-session.ps1` takes the mutex `Local\tsukiweb-session` at its start, and a second launch logs `another session is already running: this launch does nothing` and exits. It was deployed to both laptops' `C:\Tools\tsukiweb\` and the package (hash `01859D1A3FA4…`) at 18:11–18:15, before the deletion surfaced. Tested on the Surface by starting the script by hand while a session ran: exit 0 in 0.4 s, no tab, and one backup at the end (`tsukipack-12-mutex-test.txt`).
- **The state afterwards:** the control session's `backup-20261213T022719Z-diff` and the same 8,036-byte `mapping.yaml` are on both laptops.
- **The lost backup** is still in homelab's `.stversions/tsukiweb-public/backup-20261213T020234Z-diff/` (archived 02:18:11Z), and its `mapping.yaml` was the conflict copy. It was a test, so it wasn't restored. The conflict copy was deleted on 2026-12-12 (follow-up 119), and a copy is in the Surface's `~\tsukiweb-leftovers-20261212\`.
- **The Playbook** said a behind laptop's backup leaves the other laptop's backup files "in the folder". It doesn't: Ludusavi deletes them. The [research note](../research/game-save-sync.md#switching-from-laptop-a-to-laptop-b) is corrected.

**The other games** (follow-up 118, tested on the Surface on 2026-12-13): Symphonic Rain and LeyLine close their second copy themselves. 9-nine can still end with two backups, if the window its second copy opens is left there. RimWorld's wait script now has a lock on the Surface, and the Omen's copy is still to be updated. See [Syncthing § A game launched twice](../services/syncthing.md#a-game-launched-twice).

Output: `~\tsuki-diverge-1-omen.txt`, `~\tsuki-diverge-2-omen.txt` (the Omen), `~/tsuki-diverge-1-server.txt` (homelab), and the Surface's own `C:\Users\alice\AppData\Local\Syncthing\syncthing.log`.
