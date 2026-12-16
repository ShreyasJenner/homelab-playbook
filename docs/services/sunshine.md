# Sunshine

```
Status:     live (installed 2026-11-28, follow-up 84; trial finished 2026-11-29, follow-up 85)
Host:       surface, its Windows side (laptop-3, 192.0.2.12), account alice; not homelab
Exposure:   tailnet-only (both Windows Firewall rules scoped to 100.64.0.0/10 and fd7a:115c:a1e0::/48;
            web UI from the Surface itself only, origin_web_ui_allowed = pc)
URL:        https://localhost:47990 (web UI, on the Surface only)
Config:     C:\Program Files\Sunshine\config\sunshine.conf and apps.json; C:\VirtualDisplayDriver\vdd_settings.xml
Depends on: Tailscale (unattended, owned by alice); the Virtual Display Driver (ROOT\DISPLAY\0000);
            QuickSync on the Iris Xe; VoidLink - Extreme on phone (client)
Verified:   2026-11-29
```

## What it's for

Playing visual novels on the iPhone (`phone`) by streaming them from [the Surface](../hosts/surface.md)'s Windows, signed in as `alice`. The VNs stay installed on the Surface and keep their Ludusavi-wrapped shortcuts and save sync ([Syncthing](syncthing.md)). The phone gets full touch input, and the stream is a 1920×1080 virtual screen at 100% scaling, encoded as HEVC with 4:4:4 chroma, so coloured text keeps sharp edges (verified 2026-11-29). It goes direct over the tailnet, at home and away, with no vendor account in the path.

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
  - **How:** installed with `msiexec /i … /l*v ~\fu84-3-msi.log` (the log was deleted on 2026-12-12). Its features include the firewall, audio and DXGI components and no gamepad driver.
- **Service:** `SunshineService`, Automatic. It runs as SYSTEM and starts `sunshine.exe` in the active console session, so a stream shows whichever account holds the console ([Accounts and sign-in](#accounts-and-sign-in)). On 2026-11-28, `ShreyasJenner`'s disconnected session was ignored.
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
  - `.bak-20261129-debuglog` (before `min_log_level = debug`, so the current config)
  - `apps.json.bak-<date>-<time>`, one per write by `sunshine-sync-apps.ps1`. The first, `apps.json.bak-20261129-192926`, is the list as installed (Desktop and Steam Big Picture).
- **Firewall policy exports and block output:** `~\fu84-firewall-before-20261128.wfw` (before the install), `~\fu84-firewall-before-step4-20261128.wfw` (before scoping) and `~\fu84-*.txt`, all deleted on 2026-12-12.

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
  - **Output:** `~\fu85-i-*.txt` on the Surface, deleted on 2026-12-12. The during-stream reading came from a block that waits until a display other than `\\.\DISPLAY1` is active, then lists each display's size and DPI (`EnumDisplayMonitors`, `GetDpiForMonitor`).
- **GPU driver updates:** the VDD's README says to uninstall it before a major GPU driver update, or risk black screens.
- **Undo:** VDD Control's uninstall button. If that fails, run `pnputil /delete-driver oem82.inf /uninstall /force` (elevated).

### VoidLink on the iPhone

- **App:** VoidLink - Extreme on `phone`. The PC was added by IP, `192.0.2.12`. To pair, tapping the PC shows a PIN on the phone, which is entered in the web UI's **PIN** page with the device name `phone`.
- **Touch:** **Single Point**, with **gesture passthrough on**.
  - VoidLink's modes are Touchpad, Native (needs Foundation Sunshine), Native Touch (Windows sees a touchscreen) and Single Point.
  - Single Point is the absolute handler: a tap clicks under the finger, and a two-finger drag is the mouse wheel. The wheel only works with passthrough on (user, 2026-11-28).
  - A long press is a right-click (user, 2026-11-29). In VNs, a two-finger drag opens the backlog.
- **Backbone One as a mouse:** VoidLink's **Controller Mouse** mode moves the cursor from the controller. It works with `controller = disabled` (user, 2026-12-15), because VoidLink sends mouse events, not gamepad input.
  - **On and off:** hold **L1** in a stream to open VoidLink's radial menu, then pick **Controller Mouse**. Pick it again to turn it off.
  - **Defaults** (from VoidLink's source, `VoidLink/Input/ControllerNavigator.swift`): the right stick moves the cursor, the left stick is the mouse wheel, D-pad right is a left-click, and D-pad down is a right-click. The stick, the buttons and the cursor speed are VoidLink settings.
  - **No buttons as keyboard keys:** VoidLink sends A/B/X/Y and the other buttons only as gamepad buttons, which Sunshine drops while the controller is off. Its keyboard keys come only from on-screen widgets and the Toolbox's command list (source read 2026-12-15).
- **Video:**
  - codec HEVC, YUV 4:4:4 on
  - 1920×1080, Optimize game settings on
  - 60 fps, 30 Mbps
- **4:4:4: verified end to end** (2026-11-29, follow-up 85 (a)):
  - **The phone decodes it:** VoidLink's statistics overlay, set to **Detailed**, shows `HEVC YUV444`. The simpler overlay level shows no codec line, which is why the first trial didn't see it.
  - **Sunshine sends it:** at `min_log_level = debug`, the log showed:
    - the phone's request, `x-ss-video[0].chromaSamplingType:1`
    - the HEVC probe's `YUV444: supported` (H.264: unsupported), both at startup on the panel and in the re-probe at stream start on the VDD
    - the session encoder `hevc_qsv` at **`profile: hevc rext`**, 8-bit

    At the default Info level, none of these lines appear.
  - **Debug logging records input,** including `keyboard packet` lines, so turn it on only for a test, then put it back (`sunshine.conf.bak-20261129-debuglog` is the config without it).
- **Disconnecting vs quitting:**
  - **Disconnect:** swipe in from the left edge, or leave the app. The Desktop app keeps running on the Surface, and the VDD stays the only display.
  - **Quit:** long-press **Desktop** → **Quit App**, or use the web UI's **Troubleshooting → Force Close**. Quitting ends the session and brings the panel back.

### Playing a VN

1. **Sign in to `alice` first,** at the laptop or through **Desktop** (see below). Starting a VN entry at the sign-in screen once left the game running but invisible, and Quit App was the only way out ([incident](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md)). Keep the lid open. A full battery lasts about 4½ hours of streaming ([Heat and battery](#heat-and-battery)).
2. In VoidLink, tap the Surface, then **the VN's own entry**. The panel goes dark, Ludusavi restores, and the VN opens on the phone.
3. When done, **quit from inside the VN.** Ludusavi backs up, the stream ends by itself, and the panel comes back.

Through **Desktop** instead: double-tap the VN's wrapped shortcut on the streamed desktop, quit the VN, then **Quit App**.

**Never Quit App while a VN runs.** Sunshine asks the app to close, waits the entry's `exit-timeout` (5 s), then ends its whole process tree, Ludusavi included. So no backup is made (seen 2026-11-29, [incident](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md)). If it happens anyway, back the game up by hand before its next launch: `C:\Tools\ludusavi\ludusavi.exe backup --force "<Ludusavi title>"`. Otherwise the next launch meets the backup as a downgrade.

**A window may cover the VN.** Ludusavi's own terminal window (`ludusavi.exe` is a console program) stays open behind or beside the game until it quits. That's the same with the Desktop shortcut. A window that already has the foreground, such as VS Code, can stay in front of a VN that's just started. Tap the VN's taskbar button.

**Connect first, then start the VN.** A VN that's already running when a stream starts sees its display vanish and its resolution change. On 2026-11-29, 9-nine, running full screen on the panel, crashed 18 s after a stream started ([incident](../incidents/2026-11-29-9-nine-crashed-when-a-stream-started.md)). Other VNs weren't tried that way. Started during the stream, the same VN ran normally. The same probably applies the other way, so quit the VN before **Quit App**.

### One app per VN

Since 2026-11-29 (follow-up 85 (h)), each wrapped VN has its own entry in `apps.json`, next to Desktop and Steam Big Picture. They're kept in step with the Desktop's wrapped shortcuts by **`sunshine-sync-apps.ps1`**, from the repo's `tools/`, installed in `C:\Tools\ludusavi\`.

**Adding a VN:** drag its folder onto **Add game**, as before.
- **Where Sunshine is installed,** `addgame.cmd` then runs the sync. It asks `add it? [Y/n/never]` for each new wrapped shortcut. One UAC prompt follows, then a Sunshine restart, and the VN shows in VoidLink about 30 s later (refresh the list).
- **By hand:** `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Tools\ludusavi\sunshine-sync-apps.ps1 -Apply`. Without `-Apply` it's a dry run.

**What the sync does:**
- **Entries come from the shortcuts:** an entry is made for each Desktop shortcut that runs `ludusavi.exe wrap --name "<Title>" … -- "<exe>"`. It uses the shortcut's name, its exact command, and its Start in folder.
- **Settings:** Elevated off, `auto-detach` and `wait-all` on, and `exit-timeout` 5.
- **Matching:** entries are matched by the Ludusavi title in their command, so an entry renamed in the web UI still matches. Entries that don't run `ludusavi wrap` are never touched.
- **Changes:** a changed shortcut updates its entry. An entry whose shortcut is gone is listed as an orphan, and `-Prune` removes it.
- **One game's entry:** `-Remove "<title>"` removes only the entries of that Ludusavi title, once no Desktop shortcut runs it, and adds or updates nothing. `removegame` uses it ([Syncthing § On the laptops](syncthing.md#on-the-laptops); added 2026-11-29). On 2026-11-30 it removed Hentai Prison's entry alone, with the backup `apps.json.bak-20261130-000739`.
- **"never"** writes the title to `C:\Tools\ludusavi\sunshine-ignore.txt`. Delete the line to be asked again.
- **The write:** only this step runs elevated. It backs up `apps.json` to `apps.json.bak-<date>-<time>`, re-reads the file, checks that the new JSON parses, writes it as UTF-8 without a BOM, and restarts Sunshine. It asks before restarting if the log shows a stream running. It prints an undo line.

**The first sync** (2026-11-29) added 9-nine-Episode 1, A Clockwork Ley-Line The Borderline of Dusk, Hentai Prison and Monkeys. Its backup is `apps.json.bak-20261129-192926`.

**Tested 2026-11-29 with 9-nine:**
- **19:30:36:** the display switched to the VDD before the game started.
- **19:30:47:** Sunshine ran the `wrap` command.
- **19:31:22:** Ludusavi's backup was written, then `App exited with code [0]`.
- **19:31:25:** the display reverted.

So Sunshine waits for the backup, and the stream ends by itself. Whether a Ludusavi `--gui` dialog would show on the phone is untested, because none was needed.

### Heat and battery

Measured 2026-11-29 (follow-up 85 (e)), 30 minutes of VN reading at 30 Mbps on home Wi-Fi each way, with a once-a-minute logger:

| | Plugged in | On battery |
|---|---|---|
| CPU package power (RAPL) | about 5 W, against 3.3–3.8 W idle | about 5 W |
| Whole system (battery discharge rate) | not measured | **about 9 W** (8.4–9.8 W) |
| Battery | held at 78%, not charging (the Surface's charge limit, Unverified) | 78% → 65% in 35 min, **about 22% an hour** |
| Max temperature (thermal zones) | 42–43 °C, flat | 41–43 °C, flat |
| Throttling (`% Passive Limit`) | none | none |

- **What it means:** a full battery (40,010 mWh) streams for about 4½ hours. The user noticed no fan, heat or stutter in either half.
- **Why the load is light:** QuickSync encodes in fixed-function hardware, and the panel is off during a stream.
- **Output:** `~\fu85-e-plugged.csv` and `~\fu85-e-battery.csv` on the Surface, deleted on 2026-12-12. The logger was a scratch script, not kept.

### Accounts and sign-in

Verified 2026-11-29 (follow-up 85 (f)):
- **Sunshine streams whoever holds the console.** When `ShreyasJenner` signed in, `sunshine.exe` restarted in its session, and that desktop streamed. The VDD switch, touch, scroll, and the panel coming back on Quit App all worked. Its scale looked smaller than `alice`'s (user, not measured). VNs, Ludusavi's wrapped shortcuts and Firefox (a Store app, registered per account) are `alice`'s, so switch to `alice` at the laptop before streaming a VN.
- **The lock screen streams too.** After a sign-out, the phone can connect to the sign-in screen and sign in to `alice` through the stream.
  - **Prefer a Windows Hello PIN** to the account password there. The stream is encrypted (Tailscale, and Sunshine's own input encryption), and at Info level Sunshine doesn't log keystrokes. But VoidLink's text box isn't a password field, so iOS's keyboard may learn what's typed. Reset Keyboard Dictionary clears it.
- **Signing in or out drops the stream.** VoidLink shows the PC offline for a minute or two, then it can reconnect.
  - **Signing out:** Sunshine restarted, and its display revert waited (`API is available: false`) until it could run.
  - **Signing in to `alice`:** it dropped twice. Once for the restart into the new session, then again at `ERROR_ACCESS_DENIED … failed to query display paths` while Windows finished the switch.
  - **Afterwards:** a stream worked, and Quit App left the panel as the only display.
  - **Rule:** switch accounts with no stream running, and wait until VoidLink shows the PC online.

### Away from home

Verified 2026-11-29 on the phone's mobile data (follow-up 85 (d)):
- **The path was `direct`,** to a public IPv4 endpoint, not through Tailscale's DERP relay. `tailscale ping` was 39 ms.
- **Bitrate:** at VoidLink's 10 Mbps, Sunshine set `Streaming bitrate is 7308000`. Reading text used 2–4 Mbps (Tailscale's byte counters), about 15–30 MB a minute, or 1–2 GB an hour.
- **Quality:** fine for reading, but transitions lag, the audio stutters, and CG fades drop frames (user). Sunshine logs no packet loss at Info level, so the cause is Unverified.
- **Not pursued:** streaming is mostly on home Wi-Fi. Raising the bitrate would cost more of the phone's 20 GB a month.
- **To check the path during a stream:** `tailscale status | Select-String phone`, as `alice`, shows `direct` or `relay "<region>"`.

**Verified with these VNs (user):**
- **Hentai Prison** (2026-11-28): ran and played correctly.
- **9-nine- Episode 1** (KiriKiri, 2026-11-29): reading and choices work.
- **LeyLine** (2026-11-29): reading, saving, the backlog and full screen work. It first opens windowed at a smaller size. Its `HIGHDPIAWARE` flag and the `ja-JP` locale were left as they are.

In both 2026-11-29 tests, Ludusavi's wrap backed up on each quit. No Ren'Py VN is installed, so none was tried.

**After a reboot** (verified 2026-11-29, follow-up 85 (c)):
- `SunshineService` started by itself 19 s after boot and found `hevc_qsv`.
- "PC screen only" held: before the first stream, Sunshine found the panel alone (`initial topology: [["{4714c584…}"]]`).
- The VDD was OK, and the first stream switched to it at 1920×1080 60 Hz.
- The VN entries in `apps.json` were all still there.

The Omen gets the same setup later (follow-up 86).

## Incidents

- [2026-11-28: the prep command ran after Sunshine's display switch](../incidents/2026-11-28-sunshine-prep-command-after-display-switch.md) (resolved)
- [2026-11-28: the panel came up at 100% after a custom scaling was set for the virtual display](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md) (resolved)
- [2026-11-29: the gamepad-driver prompt stayed after `controller = disabled`](../incidents/2026-11-29-sunshine-gamepad-prompt-after-controller-disabled.md) (resolved)
- [2026-11-29: 9-nine crashed when a stream started under it](../incidents/2026-11-29-9-nine-crashed-when-a-stream-started.md) (resolved)
- [2026-11-29: 9-nine stayed invisible after its entry was started at the sign-in screen](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md) (resolved)
- [2026-11-30: removegame left Hentai Prison's Sunshine app](../incidents/2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md) (resolved)
