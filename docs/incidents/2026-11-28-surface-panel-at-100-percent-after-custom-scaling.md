# The Surface's panel came up at 100%, from a custom scaling set for the virtual display

- **Date:** 2026-11-28
- **Status:** resolved (2026-11-28)
- **Service:** [Sunshine](../services/sunshine.md) (on [the Surface](../hosts/surface.md)'s Windows, account `alice`)
- **Runbook:** none (one-off)

## Symptom

After signing in to `alice` at 20:45, the Surface's panel looked "zoomed out more than default" (user). Everything on the panel was about half its usual size. It had been at 200% before (verified 2026-11-23, [LeyLine incident](2026-11-23-leyline-black-screen-on-surface.md)).

## Cause

Windows was using a **custom scaling of 100%** for every display, the panel included.

Read in `alice` on 2026-11-28, read-only:
- **Effective scale:** the panel's DPI was 96, which is 100% (`GetDpiForMonitor`, from a per-monitor DPI-aware process). The panel was active at 2256×1504, and the VDD was inactive, as it should be between streams.
- **Custom scaling:** `HKCU\Control Panel\Desktop` had `LogPixels = 96` and `Win8DpiScaling = 1`. That pair is what Settings → Display → Scale → Custom scaling writes. It overrides each display's own scale.
- **No per-display scale:** `HKCU\Control Panel\Desktop\PerMonitorSettings` didn't exist.
- **Timing:** custom scaling only takes effect after a sign-out. The 20:45 sign-in was the first since the streams that afternoon. The registry key's last-write time (20:46) is the sign-in itself, so it doesn't date the change.

**Likely origin:** on the first stream, the virtual display's scale was set to 100% ([Sunshine § Virtual Display Driver](../services/sunshine.md#virtual-display-driver)). The Sunshine page already noted that this left no `PerMonitorSettings` entry. The Scale dropdown would have created one. Custom scaling explains both that and the panel. How the 100% was entered is Unverified (Source: chat 2026-11-28).

**The earlier 200% was probably a custom scaling too.** With custom scaling off and no per-display entry, the panel came up at 150%, so 150% is Windows' recommended scale for it. A 200% chosen in the dropdown would have left a `PerMonitorSettings` entry, and there was none. So the 200% was most likely a custom scaling of 200, which the 100% replaced. Unverified: Windows keeps no record of the earlier value.

**Ruled out:**
- **Sunshine** only changes which displays are active and their resolution and refresh rate (`ensure_only_display`, `dd_resolution_option = auto`), not the scale. Its config has no scale key.
- **A leftover stream:** only the panel was active, at its native resolution.

## Fix

By the user, 2026-11-28:
1. Settings → System → Display: **Turn off custom scaling**. The panel came back at 150% (`Win8DpiScaling = 0`, 144 DPI).
2. Scale dropdown: **175%**, by choice.

Read afterwards: the panel at 168 DPI (175%), and `PerMonitorSettings\<panel ID>` with `DpiValue = 1`. `DpiValue` counts steps from the recommended scale: 150% + one 25% step = 175%. `LogPixels = 96` is left over, and Windows ignores it while `Win8DpiScaling = 0`.

A DPI-unaware program now sees a 1289×859 screen, not 1128×752. LeyLine keeps its `HIGHDPIAWARE` flag, so it isn't affected.

Checked 2026-11-29 (follow-up 85 (i), done). Through a stream, after quitting, and after a sign-out and sign-in, the panel stayed at 168 DPI with `Win8DpiScaling = 0`. Its entry is still the only one in `PerMonitorSettings`. During the stream, the VDD (`\\.\DISPLAY5`, 1920×1080) was at 96 DPI, which is 100% and its recommended scale. So it needs no setting. The dropdown couldn't be reached from the phone anyway: taps on the Scale row opened Custom scaling, which was left alone.

Undo: choose another value in the Scale dropdown.

## Lesson

A custom scale in Windows applies to every display, so it can't set one display's scale. Use the Scale dropdown for that. The dropdown's choice is saved per display, under `PerMonitorSettings`.
