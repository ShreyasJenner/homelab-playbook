# Sunshine

```
Status:     live (trial install 2026-11-28, follow-up 84)
Host:       surface, its Windows side (laptop-3, 192.0.2.12), account alice; not homelab
Exposure:   tailnet-only (both Windows Firewall rules scoped to 100.64.0.0/10 and fd7a:115c:a1e0::/48;
            web UI from the Surface itself only, origin_web_ui_allowed = pc)
URL:        https://localhost:47990 (web UI, on the Surface only)
Config:     C:\Program Files\Sunshine\config\sunshine.conf; C:\VirtualDisplayDriver\vdd_settings.xml
Depends on: Tailscale (unattended, owned by alice); the Virtual Display Driver (ROOT\DISPLAY\0000);
            QuickSync on the Iris Xe; VoidLink - Extreme on phone (client)
Verified:   2026-11-29
```

## What it's for

Playing visual novels on the iPhone (`phone`) by streaming them from [the Surface](../hosts/surface.md)'s Windows, signed in as `alice`. The VNs stay installed on the Surface and keep their Ludusavi-wrapped shortcuts and save sync ([Syncthing](syncthing.md)). The phone gets full touch input, and the stream is a 1920×1080 virtual screen at 100% scaling, encoded as HEVC. The phone asks for 4:4:4 chroma, but whether it gets it is Unverified. It goes direct over the tailnet, at home and away, with no vendor account in the path.

## Why this one

From [the VN streaming research](../research/vn-streaming-to-iphone.md), rounds 1–3:
- **Upstream Sunshine** carries every 2026 security fix. On 2026-11-28, GHSA-6jvv-jqr7-m6m3 was confirmed as CVE-2026-111044 (High), fixed in v2026.906.222525. No advisory published after v2026.914.233613 affects it. Apollo has no release with the CVE-2026-32253 fix. Vibepollo lacks the September certificate fix and ships unsigned nightlies.
- **The Virtual Display Driver** (VDD) gives a DPI-unaware VN a plain 1080p screen at 100%, instead of the panel's 2256×1504 at 175%.
- **VoidLink - Extreme** ($1.99 one-off, GPL-3.0) maps touch to mouse input with a scroll gesture, and asks for HEVC 4:4:4.

The fallbacks (Vibepollo as the host, RustDesk as the client) weren't needed.

## How it's set up

### Sunshine

- **Install:** v2026.914.233613, `Sunshine-Windows-AMD64-installer.msi`, 33,710,080 bytes.
  - **Hash:** SHA256 `1d7fed8b…847e0ccf`, the same as GitHub's asset digest.
  - **Signature:** Authenticode "David Lane", issued by Microsoft ID Verified CS AOC CA 03. That's the maintainer: `ReenigneArcher`'s GitHub profile reads "Dave Lane, LizardByte".
  - **How:** installed with `msiexec /i … /l*v ~\fu84-3-msi.log`. Its features include the firewall, audio and DXGI components and no gamepad driver.
- **Service:** `SunshineService`, Automatic. It runs as SYSTEM and starts `sunshine.exe` in the active console session, so `alice` must be the signed-in, active account. On 2026-11-28, `ShreyasJenner`'s disconnected session was ignored.
- **Startup:** about 30 s before the web UI answers, about 10 s of it spent test-encoding. "Unable to connect" right after a restart is expected.
- **Web UI login:** created on 2026-11-28 by the user. Its password is `<SUNSHINE_WEB_UI_PASSWORD>`, kept in the user's password manager.
- **Firewall:** the MSI adds two inbound Allow rules named `Sunshine` (TCP and UDP, program `sunshine.exe`, all ports, all profiles). Their remote addresses were narrowed to `100.64.0.0/10` and `fd7a:115c:a1e0::/48`. Sunshine still listens on `0.0.0.0` (47984, 47989, 47990, 48010), but only the tailnet gets through. Whether an upgrade re-creates the rules wide open is Unverified, so check them after one.
- **Encoders:** QuickSync H.264 and HEVC. AV1 fails its probe (`Current codec type is unsupported`), as expected on Iris Xe.
- **Display devices as Sunshine logs them:**
  - the panel: `{4714c584-fb6d-5cf9-ad64-e2ca8a9c2412}` (`LQ135P1JX51`)
  - the VDD: `{9acddf6d-43cc-576e-9aff-0c5fc80b4cc8}` ("VDD by MTT")
- **Paired client:** `phone` (2026-11-28).

`sunshine.conf`, complete (2026-11-29):
```
origin_web_ui_allowed = pc
upnp = disabled
output_name = {9acddf6d-43cc-576e-9aff-0c5fc80b4cc8}
dd_configuration_option = ensure_only_display
dd_resolution_option = auto
controller = disabled
gamepad_driver = vigembus
```
- `controller = disabled` + `gamepad_driver = vigembus`: no gamepad input, and no gamepad-driver prompt (2026-11-29, follow-up 85 (g); see [Gamepad](#gamepad)).
- `output_name` + `ensure_only_display`: at stream start, Sunshine makes the VDD the only active display, so the panel goes dark.
- `dd_resolution_option = auto`: the VDD gets the client's resolution, 1920×1080.
- **The end of a stream:** when the app quits, Sunshine reverts to the previous topology, the panel alone.
- **No `global_prep_cmd`:** a prep command that enabled the VDD for each stream failed. Sunshine switches displays before it runs prep commands, and reverts after their undo ([incident](../incidents/2026-11-28-sunshine-prep-command-after-display-switch.md)).

**Backups and undo files on the Surface:**
- **Config backups**, in `C:\Program Files\Sunshine\config\`:
  - `sunshine.conf.bak-20261128` (empty, as installed)
  - `.bak-20261128-display` (before the display keys)
  - `.bak-20261128-noprep` (with the prep command)
  - `.bak-20261129-gamepad` (before `controller = disabled`)
  - `.bak-20261129-gamepaddriver` (before `gamepad_driver = vigembus`)
- **Firewall policy exports:** `~\fu84-firewall-before-20261128.wfw` (before the install) and `~\fu84-firewall-before-step4-20261128.wfw` (before scoping).
- **Block output:** `~\fu84-*.txt`.

**Log noise:**
- `Warning: Unable to find MAC address for 192.0.2.12` every 2 s while a client is paired. Sunshine looks for a MAC to use for Wake-on-LAN, and the Tailscale adapter has none.
- At startup, the encoder probe logs `nvenc` as unsupported and an `av1_qsv` error, which is expected. It runs against the panel (`Desktop resolution [2256x1504]`), because `output_name` is inactive outside a stream, and finds `h264_qsv` and `hevc_qsv` (verified 2026-11-29 in the six kept logs, the oldest from 2026-11-28 17:20). An earlier start had logged `Failed to locate an output device` ×14 and `Video failed to find working encoder`. No kept log has that error.
- `Couldn't receive data from udp socket` on a disconnect.

### Gamepad

Off, because VNs only need touch and mouse (2026-11-29, follow-up 85 (g)). Two keys are needed, because the web UI's home page doesn't check `controller` before showing its gamepad notice:
- **`controller = disabled`:** no gamepad input from the client. The log's `ViGEmBus is not installed or running` and `No gamepad input is available` warnings stopped. Touch and two-finger scroll still work (user, 2026-11-29).
- **`gamepad_driver = vigembus`:** stops the "Choose Windows Gamepad Drivers" notice.
  - **Why it's needed:** the home page shows that notice whenever `gamepad_driver` is unset, whatever `controller` says. `all` or `virtualhid` show an ad for the paid Virtual HID Driver instead. `vigembus` with the controller off shows nothing. This is from the web UI's code (`assets/web/assets/index-*.js`).
  - **It's inert:** ViGEmBus isn't installed, and with the controller off Sunshine creates no gamepads.
  - **Saving in the web UI:** the Configuration page marks the driver dropdown as required, so a save there needs it set anyway.
  - **How it was found:** [incident](../incidents/2026-11-29-sunshine-gamepad-prompt-after-controller-disabled.md).

Undo: copy `sunshine.conf.bak-20261129-gamepad` back over `sunshine.conf` and `Restart-Service SunshineService` (elevated).

### Virtual Display Driver

- **What winget installs:** `winget install --id VirtualDrivers.Virtual-Display-Driver -e --version 25.7.23` (publisher PyroSoft Productions, MIT) installs only **VDD Control**, the management app. It's a portable zip, `VDD.Control.25.7.23.zip`, whose hash winget checked. It goes into `%LOCALAPPDATA%\Microsoft\WinGet\Packages\VirtualDrivers.Virtual-Display-Driver_Microsoft.Winget.Source_8wekyb3d8bbwe\`, with the alias `VDD Control`. Every executable and driver file in it is signed by SignPath Foundation, and `devcon.exe` by Microsoft.
- **Installing the driver:** use VDD Control's install button, with **VDD Control started from its package folder**. Started through the winget alias, it looks for `Dependencies\devcon.exe` under `…\WinGet\Links\` and stops. From an elevated PowerShell:
  ```powershell
  Set-Location "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\VirtualDrivers.Virtual-Display-Driver_Microsoft.Winget.Source_8wekyb3d8bbwe"; & ".\VDD Control.exe"
  ```
  Windows showed a trust prompt for the driver, which was accepted (2026-11-28). The bundled Virtual Audio Driver wasn't installed.
- **No restore point before the install:** System Protection was off on the Surface then, so none was made. It has been on since 2026-11-29 (follow-up 87, [Surface § System settings](../hosts/surface.md#system-settings)). Make a restore point before reinstalling or updating the driver, or before a GPU driver update.
- **The driver:**
  - `mttvdd.inf`, published as `oem82.inf`, provider MikeTheTech, version 11.30.4.434 (2024-12-24), signer SignPath Foundation.
  - Device `ROOT\DISPLAY\0000`. The monitor is "Generic Monitor (VDD by MTT)", `DISPLAY\MTT1337\…`.
- **`vdd_settings.xml`:**
  - one monitor
  - resolutions 800×600, 1366×768, 1920×1080, 2560×1440 and 3840×2160, plus **1280×720 at 60 Hz** (added for VNs that switch to 720p full screen)
  - global refresh rates 60–244 Hz, which apply to every resolution
  - the backup before the edit is `vdd_settings.xml.bak-20261128`

  The file is UTF-8 with a non-ASCII comment, so edit it with `[IO.File]::ReadAllText/WriteAllText` and a UTF-8 encoding. PowerShell 5.1's `Get-Content` reads it in the system code page (932) and garbles it.
- **Always enabled, inactive outside streams:** the VDD stays enabled in Device Manager, and Windows is set to "PC screen only" (`DisplaySwitch.exe /internal`). Only `\\.\DISPLAY1`, the panel, is active between streams. `ensure_only_display` activates the VDD for a stream, and the revert deactivates it again.
- **Scale: 100%, the VDD's recommended scale, with nothing set.**
  - **Measured during a stream** (2026-11-29, follow-up 85 (i)): the VDD is `\\.\DISPLAY5`, 1920×1080 at **96 DPI** and the only active display. It has no `PerMonitorSettings` entry, which is what a display at its recommended scale looks like.
  - **The panel kept its 175%** (168 DPI, `DpiValue = 1`) before the stream, after quitting, and after a sign-out and sign-in.
  - **Don't use Custom scaling.** It applies to every display, and from the next sign-in it once put the panel at 100% too ([incident](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md)). If the VDD's scale ever has to change, use the Scale dropdown, which saves for one display alone under `HKCU\Control Panel\Desktop\PerMonitorSettings`.
  - **The dropdown from the phone:** it's the box at the right edge of the Scale row. A tap anywhere else on the row opens Custom scaling instead, and that's where Single Point taps landed on 2026-11-29.
  - **Output:** `~\fu85-i-*.txt` on the Surface. The during-stream reading came from a block that waits until a display other than `\\.\DISPLAY1` is active, then lists each display's size and DPI (`EnumDisplayMonitors`, `GetDpiForMonitor`).
- **GPU driver updates:** the VDD's README says to uninstall it before a major GPU driver update, or risk black screens.
- **Undo:** VDD Control's uninstall button. If that fails, run `pnputil /delete-driver oem82.inf /uninstall /force` (elevated).

### VoidLink on the iPhone

- **App:** VoidLink - Extreme on `phone`. The PC was added by IP, `192.0.2.12`. To pair, tapping the PC shows a PIN on the phone, which is entered in the web UI's **PIN** page with the device name `phone`.
- **Touch:** **Single Point**, with **gesture passthrough on**.
  - VoidLink's modes are Touchpad, Native (needs Foundation Sunshine), Native Touch (Windows sees a touchscreen) and Single Point.
  - Single Point is the absolute handler: a tap clicks under the finger, and a two-finger drag is the mouse wheel. The wheel only works with passthrough on (user, 2026-11-28).
  - Hold for right-click: Unverified.
- **Video:**
  - codec HEVC, YUV 4:4:4 on
  - 1920×1080, Optimize game settings on
  - 60 fps, 30 Mbps
- **4:4:4: Unverified.** "HEVC YUV 4:4:4" is VoidLink's *setting*, which is what the phone asks for. Whether Sunshine sends 4:4:4 hasn't been seen: the stats overlay showed no codec line, and Sunshine's log records the colour space and bit depth of each session but not the chroma. So it's still open whether the Iris Xe encodes HEVC 4:4:4 and whether the iPhone 17 Pro Max decodes it. The startup probe runs on the panel, not the VDD, because the VDD is inactive then. It's the same GPU, but the probe hasn't been seen to report 4:4:4 (follow-up 85 (a)).
- **Disconnecting vs quitting:**
  - **Disconnect:** swipe in from the left edge, or leave the app. The Desktop app keeps running on the Surface, and the VDD stays the only display.
  - **Quit:** long-press **Desktop** → **Quit App**, or use the web UI's **Troubleshooting → Force Close**. Quitting ends the session and brings the panel back.

### Playing a VN

1. Sign in to `alice` on the Surface. Keep the lid open, and the charger in for long sessions.
2. In VoidLink, tap the Surface, then **Desktop**. The panel goes dark, and the phone shows a 1920×1080 desktop.
3. Double-tap the VN's wrapped shortcut. Ludusavi's restore and backup run as usual.
4. When done, quit the VN, then **Quit App** in VoidLink. The panel comes back.

Verified 2026-11-28 with Hentai Prison, which ran and played correctly (user). LeyLine, Ren'Py and KiriKiri VNs, away-from-home use, heat and battery, and a reboot are still to be tried (follow-up 85). The Omen gets the same setup later (follow-up 86).

## Incidents

- [2026-11-28: the prep command ran after Sunshine's display switch](../incidents/2026-11-28-sunshine-prep-command-after-display-switch.md) (resolved)
- [2026-11-28: the panel came up at 100% after a custom scaling was set for the virtual display](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md) (resolved)
- [2026-11-29: the gamepad-driver prompt stayed after `controller = disabled`](../incidents/2026-11-29-sunshine-gamepad-prompt-after-controller-disabled.md) (resolved)
