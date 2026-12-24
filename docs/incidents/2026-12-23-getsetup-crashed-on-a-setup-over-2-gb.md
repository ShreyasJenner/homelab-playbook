# getsetup's first real run stopped at the free-space check: a setup over 30 GB overflowed an Int32

- **Date:** 2026-12-23
- **Status:** resolved (2026-12-23). The fixed script then downloaded the same setup and checked it: every file matched (`~\paste-out\getsetup-20261223-164616.txt`).
- **Service:** `getsetup` on the Omen ([Syncthing § Getting a game's setup onto a laptop](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup))
- **Runbook:** none (first time)

## Symptom

The first real run, from `guest`'s Desktop shortcut, reached homelab and listed the three locations. A search for `clair` found `media/games/setups/3d/Clair Obscur - Expedition 33/` (over 30 GB). Browsing into it listed its entries with sizes. After the destination `E:\Setups and Saves\Setups` was picked, the script stopped before downloading anything:

```
getsetup: Cannot convert argument "val2", with value: "<size in bytes>", for "Max" to type "System.Int32": "Cannot convert value "<size in bytes>" to type "System.Int32". Error: "Value was either too large or too small for an Int32.""
```

Transcript: `~\paste-out\getsetup-20261223-164321.txt` (`guest` on the Omen). An earlier run, `getsetup-20261223-164216.txt`, only opened the menu and quit.

## Cause

The free-space check was `[Math]::Max(0, [double]$setup.Size - $have)`. With the literal `0` (an `Int32`) as its first argument, Windows PowerShell 5.1 chose `Max(Int32, Int32)` and tried to convert the setup's size in bytes to an `Int32`. Any setup over 2 GiB would have hit it. The tests before the first run used a scratch tree of files under 1 MB, so they never reached that size.

`[Math]::Max($total, 1)` in the progress bar of the local hashing had the same shape.

## Fix

Both calls now pass doubles: `[Math]::Max([double]0, [double]$setup.Size - [double]$have)` and `[Math]::Max([double]$total, [double]1)`. In Windows PowerShell 5.1 the old form threw on <size in bytes>, and the new one returned it. The fixed `getsetup.ps1` was copied to `C:\Tools\ludusavi\` on the Omen with the repo's hash. The previous copy is `getsetup.ps1.bak-20261223` (`~\paste-out\getsetup-fix-maxint.txt`). Undo: copy the backup back over `getsetup.ps1`.

## Also confirmed by this run

On homelab: the SSH login without a prompt, the index over both locations, the search, and browsing with sizes. The sftp download and the SHA-256 check ran on the next attempt, after the fix ([getsetup § Verified](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup)).
