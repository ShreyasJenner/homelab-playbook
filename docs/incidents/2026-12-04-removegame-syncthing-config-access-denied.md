# removegame couldn't read Syncthing's config from a second account and said it wasn't there

- **Date:** 2026-12-04
- **Status:** resolved (2026-12-04)
- **Service:** [Syncthing](../services/syncthing.md) (`removegame`, as `ShreyasJenner` on the Surface's Windows)
- **Runbook:** none (one-off). The tool is in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops).

## Symptom

During follow-up 92's drag test, a non-elevated `removegame` run as `ShreyasJenner` on Fields of Mistria printed two red `Test-Path : Access is denied` errors for `C:\Users\alice\AppData\Local\Syncthing\config.xml`, at `ludusavi-remove-game.ps1:277`. Then it printed `Syncthing: no config.xml found to ask it` (`~\removegame-20261204-221318.txt`). The file exists. The same day's elevated run read it and reported homelab at 100%.

## Cause

Syncthing runs as alice, so its `config.xml`, which holds the API key, is in alice's profile. A second account can't read that profile without admin. `Wait-SyncthingPush` filtered its candidate paths with a bare `Test-Path`, which writes an error for an access-denied path and returns `$false`. The function then took "denied" for "missing". The step is best effort, so the run went on correctly. Only the message was wrong. Nothing was removed (the user typed `no` at the prompt, as planned).

## Fix

- **`tools/ludusavi-remove-game.ps1`:** each path is tested with `Test-Path -ErrorAction Stop` inside `try`/`catch`. When a path is denied and none is readable, the script says the config is in another account's profile and that an elevated run checks Syncthing. Before the change, `Test-Path -ErrorAction Stop` on alice's path was checked to throw `UnauthorizedAccessException`, so the `catch` gets it.
- **On the Surface (2026-12-04, verified, `~\fu92-4-fix.txt`):**
  - The fixed script was copied to `C:\Tools\ludusavi\`. Its SHA-256 with CRs stripped matches the repo's.
  - The same non-elevated run on Fields of Mistria printed the new line, with no `Test-Path` errors, and stopped with nothing removed.
  - The previous copy is `ludusavi-remove-game.ps1.bak-20261204`. Undo: `Copy-Item C:\Tools\ludusavi\ludusavi-remove-game.ps1.bak-20261204 C:\Tools\ludusavi\ludusavi-remove-game.ps1`.
