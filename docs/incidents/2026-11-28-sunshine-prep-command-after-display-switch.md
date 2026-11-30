# Sunshine's prep command enabled the virtual display too late, so the stream mirrored the panel

- **Date:** 2026-11-28
- **Status:** resolved (2026-11-28)
- **Service:** [Sunshine](../services/sunshine.md) (on the Surface's Windows)
- **Runbook:** none (one-off, found during the trial install, follow-up 84)

## Symptom

The plan was to keep the Virtual Display Driver (VDD) disabled outside streams. A `global_prep_cmd` would enable it at stream start (`pnputil /enable-device ROOT\DISPLAY\0000`) and disable it afterwards. On the first stream:
- The iPhone showed the Surface's own 2256×1504 desktop, mirrored, instead of a 1920×1080 virtual screen.
- The panel stayed on and "zoomed in" for a moment, then went back to normal (user). That was Windows adding the VDD in Duplicate mode.

## Cause

Sunshine switches displays **before** it runs prep commands, and reverts **after** their undo. From the log:

```
12:52:58.040  Error: Device "{9acddf6d-43cc-576e-9aff-0c5fc80b4cc8}" is not available in the system!
12:52:58.041  Error: Display device configuration failed with result: DevicePrepFailed
12:53:05.490  Info: Executing Do Cmd: [pnputil /enable-device ROOT\DISPLAY\0000]
```

It didn't retry, and captured the panel (`Desktop resolution [2256x1504]`). At the end of the stream:

```
13:04:35.297  Info: Executing Undo Cmd: [pnputil /disable-device ROOT\DISPLAY\0000]
13:04:39.467  Error: Device {9acddf6d-…} does not exist in the available path source data!
13:04:39.469  Warning: Failed to revert display device configuration (will retry once devices are added or removed). Enabling all of the available devices:
```

The panel came back only through that fallback.

The research had flagged this order as Unverified, with this fallback ready ([research](../research/vn-streaming-to-iphone.md), § The streamer on the Surface).

How the other explanations were ruled out:
- **The VDD and `ensure_only_display` themselves:** a control test. The client disconnected without quitting, so the app, and with it the enabled VDD, stayed up, and then resumed. Sunshine applied the settings on resume: `Display device configuration applied successfully`, then `Desktop resolution [1920x1080]`. The panel went dark, and the phone showed the virtual display.
- **A wrong `output_name`:** the same `device_id` worked on resume.
- **The encoder:** the mirrored stream played, and the startup probe had found `hevc_qsv`.

## Fix

- **The prep command:** `global_prep_cmd` was removed from `sunshine.conf` (backup `sunshine.conf.bak-20261128-noprep`).
- **The VDD:** enabled for good (`pnputil /enable-device ROOT\DISPLAY\0000`).
- **Windows topology:** set to "PC screen only" (`DisplaySwitch.exe /internal`), so the VDD is present but inactive between streams.
- **Result:** a plain connect applied the settings at once, and a VN ran on the virtual display. Quitting reverted to the panel with no errors (13:09:14 and 13:12:43).

Undo:
```powershell
Copy-Item "C:\Program Files\Sunshine\config\sunshine.conf.bak-20261128-noprep" "C:\Program Files\Sunshine\config\sunshine.conf" -Force; pnputil /disable-device ROOT\DISPLAY\0000; Restart-Service SunshineService
```

Side effect: Sunshine's startup encoder probe now fails (`Failed to locate an output device`, `Video failed to find working encoder`), because `output_name` is inactive at startup. Each launch probes again after the display switch and finds `hevc_qsv`. Whether 4:4:4 negotiates at all, in this setup or the earlier one, is follow-up 85 (a).

Correction, 2026-11-29: the six kept logs, from 2026-11-28 17:20 on, don't have that error. In them, the startup probe runs against the panel (`Desktop resolution [2256x1504]`) and finds `h264_qsv` and `hevc_qsv`. The failure was seen at an earlier start only. 4:4:4 does negotiate in this setup. The probe reports HEVC `YUV444: supported` at startup and again at stream start, and the stream runs at `profile: hevc rext` (follow-up 85 (a), done 2026-11-29).

## Lesson

A Sunshine prep command can't create the display that `output_name` names. The display has to exist, enabled though it may be inactive, before the client connects.
