# removegame left Hentai Prison's Sunshine app and misread Syncthing as disconnected

- **Date:** 2026-11-30
- **Status:** resolved (2026-11-30)
- **Service:** [Syncthing](../services/syncthing.md) (game-save sync with Ludusavi, `removegame`, on the Surface's Windows) and [Sunshine](../services/sunshine.md)
- **Runbook:** none (one-off). The tool is in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops).

## Symptom

The first real `removegame` run removed Hentai Prison from the Surface (output `~\removegame-20261130-000237.txt`, deleted on 2026-12-12; started by dragging `Desktop\Hentai Prison.lnk` into the window). The saves were checked `Same` as the newest backup, the shortcut was retired, and the 6.66 GB folder was deleted. Two steps went wrong:

- **Sunshine:** `sunshine-sync-apps.ps1 -Remove "Hentai Prison"` listed every app as `ok` and Hentai Prison as `orphan … -Prune removes it`, then printed "Nothing to change." The app is still in `apps.json`.
- **Syncthing:** it reported "homelab isn't connected now". Syncthing's API showed homelab connected since 2026-11-29 22:14 (local time), and `ludusavi` at 100% for it with 0 items needed (checked 2026-11-30). The transcript also has a stray `PS>TerminatingError(): "The pipeline has been stopped."` line from the same step.

## Cause

- **Sunshine:** PowerShell variable names ignore case. The new `-Remove` parameter is `$Remove`, and the script's existing list of apps to drop was `$remove = @()`. That line cleared the parameter before it was used, so the script ran as a plain sync.
- **Syncthing:** in Windows PowerShell 5.1, `Invoke-RestMethod` sends a JSON array down a pipeline as one object. Piped straight into `Where-Object { $_.name -match 'homelab' }`, the whole device list passed, so `$srv.deviceID` held both device IDs and the connection lookup came back empty. This was reproduced offline with `Write-Output -NoEnumerate` (old code: `A,B`; fixed code: `B`). The stray line came from the `Select-Object -First 1` after it.

Neither touched the saves. The backups, all 7 with the newest full one `backup-20261130T074210Z`, are in `C:\GameSaves\ludusavi\Hentai Prison\`, and a restore preview finds all 52 files (checked 2026-11-30). The `vn-manifest.yaml` entry is unchanged.

## Fix

- **`tools/sunshine-sync-apps.ps1`:** the internal list is now `$drop`.
- **`tools/ludusavi-remove-game.ps1`:** the device list is assigned to a variable before filtering, and `[0]` replaces `Select-Object -First 1` in that function.
- **On the Surface (2026-11-30, verified):**
  - Both fixed scripts were copied to `C:\Tools\ludusavi\`, with the same SHA-256 hashes as the repo's. The previous copies are `*.bak-20261130` (`~\removegame-fix-1.txt`, deleted on 2026-12-12).
  - `sunshine-sync-apps.ps1 -Remove "Hentai Prison"` listed only `remove  Hentai Prison` in its dry run. With `-Apply` it removed that app alone, backed up `apps.json` to `apps.json.bak-20261130-000739`, and restarted SunshineService (`~\removegame-fix-2.txt`, `-3.txt`, deleted on 2026-12-12).
  - `apps.json` now lists Desktop, Steam Big Picture, 9-nine-Episode 1, A Clockwork Ley-Line The Borderline of Dusk, Monkeys and Symphonic Rain.
  - Undo, elevated: `Copy-Item 'C:\Program Files\Sunshine\config\apps.json.bak-20261130-000739' 'C:\Program Files\Sunshine\config\apps.json' -Force; Restart-Service SunshineService`.
- **Syncthing fix verified (2026-12-04):** the next real run, on RimWorld from an elevated PowerShell (follow-up 92), printed `Syncthing: homelab (homelab) has all of ludusavi (100%)` (`~\fu92-2-remove.txt`, as `ShreyasJenner`).
