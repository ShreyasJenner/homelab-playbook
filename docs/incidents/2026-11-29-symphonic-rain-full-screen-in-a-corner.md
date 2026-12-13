# Symphonic Rain's full screen filled only a corner of the Surface's panel

- **Date:** 2026-11-29 (seen before 23:48), diagnosed 2026-11-30
- **Status:** resolved (2026-11-30). Windows' Program Compatibility Assistant had already applied the fix, and full screen was verified afterwards.
- **Service:** [Syncthing](../services/syncthing.md) (the game-save sync's games, on [the Surface](../hosts/surface.md)'s Windows, account `alice`)
- **Runbook:** [A VN's picture is wrong on the Surface's panel](../runbooks/vn-display-wrong-on-surface.md)

## Symptom

On 2026-11-29, Symphonic Rain (the Steam English release, `C:\Games\Symphonic Rain\SR_En.exe`) was started from its Ludusavi-wrapped Desktop shortcut on the Surface's panel. Full screen was set in the game. The panel dropped to a lower resolution, but the game sat in one corner, with the desktop around it (user).
- **First try:** this was the first time full screen was tried in this game.
- **The Omen:** full screen works there (user).
- **Other VNs:** none showed this.

## Cause

**The game is system-DPI-aware, and its full-screen mode has a lower scale than the desktop.** Read on 2026-11-30:
- **The manifest:** `SR_En.exe` (32-bit, Direct3D 9) has `<dpiAware>true</dpiAware>`. So the game keeps the DPI from sign-in, 168 (175%).
- **The full-screen mode:** the game switches the panel to **1280×720**. Windows gives that mode **96 DPI** (100%).
- **What follows without a fix:** Windows shrinks the system-aware window by 96/168. A 1280×720 window then shows as about 731×411 in the top-left, with the 1280×720 desktop around it. That's what the user saw.
- **On the Omen:** the scale is probably lower, so the mismatch is small or none. Its resolution and scale weren't read.

**Then Windows fixed it on its own.** At **23:48:26**, 18 minutes after the game's files were written (23:30:38), the Program Compatibility Assistant logged event 17, `Exe: C:\Tools\ludusavi\ludusavi.exe ResolverName: HIGHDPIAWARE`. It names Ludusavi because the wrap started the game.
- **What it wrote:** `C:\Games\Symphonic Rain\SR_En.exe = HIGHDPIAWARE` under `HKCU\…\AppCompatFlags\Layers`, at 23:48:25 by the key's last-write time.
- **How to tell it apart:** PCA writes the value with no `~`. The Compatibility tab writes `~ HIGHDPIAWARE`, like LeyLine's.

**Run with the fix in place (2026-11-30, 00:16):**
- **Logged:** `panel 1280x720 | window at 0,0 size 1280x720 monitor DPI 96 window DPI 168 awareness 2`, and the user saw full screen working.
- **What it shows:** `awareness 2` (per-monitor) is the layer at work. The manifest alone gives 1, and the window fills the mode.
- **Not reproduced:** the failure itself. Its window size is worked out from the DPIs, not measured. That the failing run came before PCA's fix follows from PCA's resolver being triggered by the problem.

**Ruled out:**
- **The game's config, synced from the Omen:** `%LOCALAPPDATA%\KOGADO\SRIntl\SR.ini` holds no resolution, only `WindowMode=ON`. There is only one Ludusavi backup, the Surface's own, `backup-20261130T081233Z`, and its `SR.ini` matches the live file.
- **A missing mode:** the panel offers `1280x720` among 24 modes, and switched to it.
- **A second display:** only `\\.\DISPLAY1` was attached.
- **The game's `ChangeResolution.exe`:** it holds a resolution list and `SR.ini`, but no `AppCompatFlags` or `HIGHDPIAWARE` strings, so it didn't write the layer.
- **Full-screen optimizations:** not needed to explain the symptom, since the window filled the screen once the DPI matched.

## Fix

None by hand. PCA's `HIGHDPIAWARE` value is kept. It's in alice's `HKCU`, for this exe path, so a reinstall to another path or another account would need it again ([runbook](../runbooks/vn-display-wrong-on-surface.md#fix)).
- **Undo:** `Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' -Name 'C:\Games\Symphonic Rain\SR_En.exe'`. That brings the corner back.
- **Output:** `~\symrain-1.txt`, `~\symrain-2.txt` and `~\symrain-3.txt` on the Surface, deleted on 2026-12-12. The logger became [`vn-display-check.ps1`](../runbooks/vn-display-check.ps1).

The first probe's display section printed nothing. PowerShell passes `$null` to a .NET `string` parameter as `""`, so `EnumDisplayDevices("")` failed. The checker now makes that call from C#.

## Lesson

On the Surface, a VN that changes the display mode for full screen gets a different scale in that mode (1280×720 → 100%). Any game that isn't per-monitor aware then draws at the wrong size. `HIGHDPIAWARE` fixes it.

Windows may apply that fix by itself after the first bad run. So a display problem seen once should be retried, and the Layers key read, before anything is changed.
