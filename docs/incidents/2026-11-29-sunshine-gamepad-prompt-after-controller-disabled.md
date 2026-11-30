# Sunshine's gamepad-driver prompt stayed after `controller = disabled`

- **Date:** 2026-11-29
- **Status:** resolved (2026-11-29)
- **Service:** [Sunshine](../services/sunshine.md) (on the Surface's Windows)
- **Runbook:** none (one-off, found during follow-up 85 (g))

## Symptom

The web UI's home page kept showing "Choose Windows Gamepad Drivers". VNs need no gamepad, so the drafted fix was `controller = disabled` in `sunshine.conf`. After the change and a service restart, the log read `'controller' = disabled`. Its `ViGEmBus is not installed or running` and `No gamepad input is available` warnings were gone. But the prompt was still on the home page (user).

## Cause

The prompt comes from the web UI, not from Sunshine's own checks, and it depends on `gamepad_driver`, not on `controller`. In `assets/web/assets/index-*.js`, the home page's `virtualInputNotice` (v2026.914.233613) does this:
- **`gamepad_driver` unset:** "Choose Windows Gamepad Drivers", whatever `controller` says.
- **`all` or `virtualhid`, with the Virtual HID Driver not installed:** an "Optional Virtual HID Driver Upgrade" notice for the paid driver.
- **`vigembus`:** a ViGEmBus warning only if the controller is enabled and ViGEmBus is missing or outdated. Otherwise nothing.

## Fix

`gamepad_driver = vigembus` added alongside `controller = disabled`, after the backup `sunshine.conf.bak-20261129-gamepaddriver`, then `Restart-Service SunshineService`. The prompt is gone (user). The log reads both keys and has no ViGEmBus warning. The setting is inert: ViGEmBus isn't installed, and with the controller off no gamepad is created. Touch and two-finger scroll still work.

Undo: copy `sunshine.conf.bak-20261129-gamepaddriver` back over `sunshine.conf` (or `.bak-20261129-gamepad` for both keys) and restart the service, elevated.

## Lesson

A notice in Sunshine's web UI may not follow the setting it seems to be about. Before guessing at keys, read the condition in the web UI's own bundled code, which is in `C:\Program Files\Sunshine\assets\web\assets\`.
