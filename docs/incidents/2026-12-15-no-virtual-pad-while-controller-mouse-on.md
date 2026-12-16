# No virtual pad while VoidLink's Controller Mouse was on

- **Date:** 2026-12-15
- **Status:** resolved (2026-12-15)
- **Service:** [Sunshine](../services/sunshine.md) (on the Surface's Windows), with VoidLink on `phone`
- **Runbook:** none (one-off, found during follow-up 128)

## Symptom

Follow-up 128 had just turned Sunshine's gamepad on (`controller = enabled`, `gamepad = x360`, ViGEmBus installed). In a Desktop stream with the Backbone One attached, `joy.cpl` had no controller whose Properties could be opened: the button was greyed out (user).

## Cause

Sunshine had created no virtual pad. The stream had started at 16:53:46, but the log had no gamepad line after it, and Device Manager showed only "Nefarius Virtual Gamepad Emulation Bus", with no "Xbox 360" device. Sunshine creates the pad only when the client reports a controller or sends its first controller input.

VoidLink's **Controller Mouse** mode was still on. While it's on, VoidLink turns the controller into mouse events and sends no gamepad packets at all (VoidLink's source, read the same day). This was known from the source, and the HOWTO's step 5 said to turn it off first, but that hadn't been done yet when `joy.cpl` was opened.

## Fix

Controller Mouse turned off in VoidLink (user). At 17:02:18 Sunshine logged `Gamepad 0 will be Xbox 360 controller (manual selection)`, and Device Manager showed "Xbox 360 Controller for Windows" (`USB\VID_045E&PID_028E`) and its "HID-compliant game controller", both OK. In `joy.cpl`, every button lit up except the Backbone and capture buttons ([Sunshine § Gamepad](../services/sunshine.md#in-a-stream)).

## Also on the way

- **The restore point before ViGEmBus wasn't made at first.** Windows had made one that day ("Installed Nextcloud", #6), and it allows one every 24 hours by default. `Checkpoint-Computer` only warned, and the warning went to the screen, not to the `Tee-Object` file, because `2>&1` doesn't carry the warning stream. The block's guard stopped before the install, as written. The fix: set `SystemRestorePointCreationFrequency = 0` (DWORD) under `HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore`, make the restore point, and delete the value again, all in one elevated block. That made #7, "fu128 before ViGEmBus" ([Surface § System settings](../hosts/surface.md#system-settings)).
- **The first Symphonic Rain auto profile probably couldn't match.** AntiMicroX's dialog saved the exe as `C:/Games/Symphonic Rain/SR_En.exe` with an exact window title. AntiMicroX switches only when every filled-in field matches, and compares the exe as a plain string with the path Windows reports, which has backslashes (`autoprofilewatcher.cpp`, 3.6.2). It hadn't failed visibly, because AntiMicroX reopens the last profile used. The entry was changed to the backslash path with no title, and it switched when the game took focus (user).

## Lesson

When a client-side mode turns a controller into mouse input, the host sees no controller at all. Check `Get-PnpDevice` for the virtual pad and the log for `Gamepad 0 will be …` before looking at drivers.
