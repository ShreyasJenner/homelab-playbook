# Research: playing visual novels on the iPhone, streamed from a laptop

```
Question:   How can visual novels running on the HP Omen's Windows (account alice) be played from the
            iPhone with full touch interaction, direct over the tailnet, at home and away?
            Pick one setup and a runner-up.
Researched: 2026-11-28 (round 1; round 2 pending, see Brief Q16), from GitHub repos (READMEs, source, releases, PRs, advisories) and the GitHub API,
            App Store listings, official docs (Sunshine, Tailscale, Microsoft Learn, RustDesk). No host access.
Fits:       Sunshine on the Omen's Windows, streaming alice's session, and VoidLink on phone; tailnet-only
            (Windows Firewall scoped to the tailnet, the phone connects to 192.0.2.11). Nothing on homelab.
```

No streaming or remote-play service exists. VNs (DRM-free GOG/JAST titles on Japanese engines, Ren'Py, KiriKiri and others) are installed in `C:\Games` on two dual-boot Windows laptops, the HP Omen (`desktop-pc`, `192.0.2.11`) and the Surface (`laptop-3`, `192.0.2.12`). Each laptop also boots Linux, so its Windows side is often off. Every VN is started from a desktop shortcut that runs `ludusavi wrap --force --ask-downgrade --gui --name "<title>" -- <game.exe>`, and the saves sync to homelab through [Syncthing](../services/syncthing.md) ([research](game-save-sync.md)). VNs live in bob's leisure account `alice`. Each laptop also has a dev account (`guest` on the Omen, `ShreyasJenner` on the Surface). Both laptops' system locale is `ja-JP`. That's verified on the Surface but Unverified on the Omen. The Surface needs `HIGHDPIAWARE` for `LeyLine.exe` ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)). Every device is on the tailnet, the iPhone (`phone`) included. Home internet is behind CGNAT, and the default Exposure is tailnet-only ([ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md)). Tailscale on the Omen's Windows isn't in unattended mode yet (follow-up 74), and on the Surface it is ([Tailscale](../services/tailscale.md)). Nothing below has been run on a laptop or the iPhone.

Repo numbers are from the GitHub API on 2026-11-28 unless dated otherwise. "Open" is GitHub's `open_issues_count`, which counts PRs too.

## Summary

1. **Recommended: Sunshine on the Omen + VoidLink on the iPhone, in VoidLink's absolute touch mode.**
   - [Sunshine](https://github.com/LizardByte/Sunshine) is the open-source host for Moonlight clients (GPL-3.0). Latest stable is v2026.914.233613 (2026-09-15), with nightly pre-releases up to 2026-11-28. It has 44 033 stars and 176 open.
   - [VoidLink](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm) is a touch-oriented Moonlight fork (GPL-3.0, 1 199 stars, last push 2026-11-16). On the App Store it's "VoidLink - Extreme", a one-off $1.99, with one optional $5.49 "Drawing Toolkit" in-app purchase and "Data Not Collected" ([App Store](https://apps.apple.com/us/app/voidlink-extreme/id6755103808), 2026-11-28).
   - In absolute mode, a tap clicks where the finger is, a 0.65 s hold is a right-click, and a two-finger drag scrolls (mouse wheel, so the backlog works). A multi-finger tap opens the keyboard.
   - The listing advertises YUV 4:4:4, the biggest lever on text sharpness. Sunshine encodes 4:4:4 on NVIDIA and Intel GPUs but not on AMD ([PR #2533](https://github.com/LizardByte/Sunshine/pull/2533)).
   - The stream goes straight to the Omen's tailnet IP, with no account anywhere.
2. **Runner-up: RustDesk with direct IP access over the tailnet, in Touch mode.** It's free and open source (AGPL-3.0), and no rendezvous server or account is needed when you connect by IP. A tap is a left-click, a long tap a right-click, and a three-finger vertical drag is the mouse wheel ([gesture help](https://github.com/rustdesk/rustdesk/blob/master/flutter/lib/mobile/widgets/gesture_help.dart)). It has a "True color (4:4:4)" option. It runs over TCP, which suits a path through DERP, but it's a remote-desktop tool, not a game streamer, so expect softer motion and more latency (Unverified until the trial).
3. **Host variant to keep in mind: Vibepollo instead of Sunshine**, when a virtual display matters (the Surface, or the Omen with its lid closed). It's an Apollo fork with a bundled virtual display that matches the client's resolution ([README](https://github.com/Nonary/vibepollo)). It's young, releases almost daily, and describes itself as "AI-enhanced". **Apollo itself is not a candidate:** its last stable release is v0.4.6 (2025-07-13), and the fix for a critical authentication bypass (CVE-2026-32253) is merged in its source but in no release ([PR #1496](https://github.com/ClassicOldSong/Apollo/pull/1496)).
4. **Free fallback client: upstream Moonlight for iOS.** It's free and open source, but its last App Store version is 9.0.2 (2024-02-26) ([App Store](https://apps.apple.com/us/app/moonlight-game-streaming/id1000551566)). Its absolute mode has no scroll gesture and no right-click other than the long press, and its settings have no 4:4:4 option.
5. **Windows RDP with Windows App on iOS** has good direct touch, but only on Windows Pro (edition Unverified on the Omen). It locks the console session, it's closed source, and direct touch has no listed scroll gesture. Third choice at most.
6. **Out (dealbreakers):** Steam Link/Remote Play (needs Steam logged in on the host), Parsec and Chrome Remote Desktop (vendor accounts and vendor signalling). Native iOS ports of VNs are out of scope. A few titles have them, but that's a different library.

## Comparison

Criteria are in the brief's weight order. "Dealbreakers" means: no vendor account or vendor relay in the stream path, and no subscription.

| | 1. Text sharpness | 2. Direct touch | 3. Tailnet, home and away | 4. Setup and upkeep on the laptop | 5. Battery and heat | 6. Latency | Dealbreakers | Open source |
|---|---|---|---|---|---|---|---|---|
| **A. Sunshine + VoidLink** (recommended) | HEVC/AV1 up to the client's bitrate; 4:4:4 on NVIDIA/Intel encoders, if the iPhone decodes it (Unverified) | Tap = click at finger, hold = right-click, two-finger drag = wheel, multi-finger tap = keyboard; also native Windows touch mode | UDP; Moonlight caps packets at 1024 B for 100.x addresses, under Tailscale's 1280 MTU; DERP path Unverified | One installer, runs as a service; pair once; app list or Desktop | Hardware decode on the phone; hardware encode on the laptop | Lowest | Pass ($1.99 one-off) | Yes (GPL-3.0, client and host) |
| **B. RustDesk direct IP** (runner-up) | "True color (4:4:4)" option; codec quality on iOS Unverified | Touch mode: tap = left, long tap = right, one-finger move = drag, three-finger vertical = wheel | TCP 21118 to the tailnet IP; no rendezvous server | Install, enable direct IP access, set a password | Unverified | Higher than A (Unverified) | Pass (free) | Yes (AGPL-3.0) |
| **C. Vibepollo + VoidLink** (host variant) | As A, plus a virtual display at the phone's resolution | As A | As A | As A, but nightly cadence, young fork | As A; laptop panel can stay off | As A | Pass | Yes (GPL-3.0) |
| **D. Sunshine + upstream Moonlight** | HEVC/AV1; no 4:4:4 setting | Tap = click at finger, hold = right-click; **no scroll** in absolute mode; three-finger tap = keyboard | As A | As A | As A | As A | Pass (free) | Yes |
| **E. RDP + Windows App** | RDP graphics, resolution follows the client; codec details for iOS Unverified | Direct touch: tap = left, hold = right; wheel only in Mouse pointer mode | TCP/UDP 3389 to the tailnet IP | Needs Windows Pro; locks the console | Unverified | Medium | Pass (free, no account for a PC by IP) | No |
| **Apollo** (original) | As C | As A | As A | No release with the 2026 CVE fix | | | Pass | Yes, but unmaintained releases |
| **Steam Link** | | | Remote Play outside home Unverified | Steam on the host | | | **Fails**: Steam account on the host | No |
| **Parsec, Chrome Remote Desktop** | | | Vendor signalling (STUN/TURN) | | | | **Fail**: vendor account | No |

## Touch mapping per client

What a VN needs: a tap to advance and pick choices, a right-click (hides the text box or opens the menu in most engines), a mouse wheel (up opens the backlog in many engines, Unverified per engine), and a keyboard now and then (Ctrl to skip, name entry).

**VoidLink** ([source, `Integration` branch](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/tree/Integration/VoidLink/Input)). The touch modes are `Native`, `NativeOnly`, `Relative`, `Absolute` and `Disabled` ([StreamView.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/StreamView.m)). For VNs use **Absolute**. From [AbsoluteTouchHandler.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/AbsoluteTouchHandler.m):
- **Tap:** the cursor jumps to the finger and left-clicks. Taps within a small deadzone of the last one don't move the cursor, which "makes double-clicking easier". An optional delayed left-click setting exists.
- **Hold still for 0.65 s** (`LONG_PRESS_ACTIVATION_DELAY`): right-click.
- **One-finger drag:** a left-button drag.
- **Two fingers:** these cancel the click. With gesture passthrough on, they go to the gesture handler, which sends **two-finger drag as mouse wheel**, with optional horizontal scroll, inertia, and a scroll-sensitivity setting ([RelativeTouchGestureHandler.swift](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/RelativeTouchGestureHandler.swift)). The setting's label in the app is Unverified.
- **Keyboard:** a multi-finger tap, with the finger count set by `keyboardToggleFingers`.
- **Edges:** touches that start near the left or right edge in the top 40% of the screen aren't sent to the PC. They're presumably kept for VoidLink's own UI (Unverified).
- **Native** mode passes real touch points to Windows. Sunshine accepts them with `native_pen_touch`, on by default ([configuration](https://github.com/LizardByte/Sunshine/blob/master/docs/configuration.md)). Windows then turns a tap into a click for older programs, but whether a VN engine sees a two-finger pan as a wheel is Unverified. Absolute is the safer default.
- **Relative** mode is the trackpad fallback. It has a "zoom viewport" option that pinch-zooms the stream locally, which helps with small text.

**Upstream Moonlight iOS** ([master](https://github.com/moonlight-stream/moonlight-ios/tree/master/Limelight/Input)). The Touch Mode setting picks Touchpad or Absolute.
- **Absolute** ([AbsoluteTouchHandler.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/AbsoluteTouchHandler.m)): a tap left-clicks at the finger, a 0.65 s hold is a right-click, and a drag is a left drag. **Any second finger is ignored, so there's no scroll.** The on-screen controls are disabled in this mode.
- **Touchpad** ([RelativeTouchHandler.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/RelativeTouchHandler.m)): a tap is a left-click, a two-finger tap a right-click, a two-finger vertical drag scrolls, and a 0.65 s hold then drag is a left drag.
- **Both modes:** a three-finger tap toggles the keyboard. Its toolbar has Windows, Esc, Tab, Shift, Ctrl, Alt and Delete ([StreamView.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/StreamView.m)).

**RustDesk** ([gesture help](https://github.com/rustdesk/rustdesk/blob/master/flutter/lib/mobile/widgets/gesture_help.dart)). The mode is switched from the bottom toolbar ([mobile manual](https://rustdesk.com/docs/en/manual/mobile/)).
- **Touch mode:** one-finger tap = left mouse, long tap = right mouse, one-finger move = mouse drag, three fingers vertically = mouse wheel, two-finger move = move the canvas, pinch = zoom the canvas.
- **Mouse mode:** the same, except double-tap and move is a drag, and a two-finger tap is also a right-click.

**Windows App (RDP)** ([Microsoft Learn](https://learn.microsoft.com/en-us/windows-app/input-keyboard-mouse-touch-pen), iOS tab).
- **Direct touch:** tap = left-click, tap and hold = right-click, and native Windows touch and multi-touch are supported. No wheel gesture is listed.
- **Mouse pointer:** tap = left-click, two-finger tap or hold = right-click, double-tap and hold then drag = left drag, two-finger hold then drag = mouse wheel. Pinch zoom stays local.

## Text sharpness

- **Resolution.** VN engines draw at a fixed size, often 1280×720 or 1920×1080. Streaming more pixels than the game draws adds nothing. Stream the desktop at the Omen panel's resolution (Unverified, probably 1920×1080) and let the iPhone letterbox it. Run VNs full screen.
- **Bitrate.** Moonlight's slider goes up to 150 Mbps ([SettingsViewController.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/ViewControllers/SettingsViewController.m)). VN screens are mostly static, so 20-40 Mbps at home is plenty to try first (Unverified). Lower it away from home.
- **Codec.** Prefer HEVC. The client only offers AV1 when the iPhone decodes it in hardware (`VTIsHardwareDecodeSupported`, same file). NVENC has no hardware AV1 4:4:4 ([PR #2533](https://github.com/LizardByte/Sunshine/pull/2533)), so **HEVC 4:4:4** is the target for sharp coloured text edges.
- **4:4:4 needs everything to line up:** Sunshine on an NVIDIA or Intel encoder (not AMD, per the PR), a client that asks for it (VoidLink advertises it, upstream Moonlight iOS has no option), and an iPhone that decodes it in hardware (VoidLink says it "requires hardware decoding", and which iPhones do is Unverified). If any link is missing, the stream falls back to 4:2:0.
- **Hybrid GPUs.** Sunshine captures with Desktop Duplication, "only from the GPU driving the display" ([getting started](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2getting__started.html)). On an Optimus laptop, the internal panel is often wired to the iGPU. So the encoder (and 4:4:4 support) may be the Intel or AMD iGPU, not the dGPU, unless the laptop's MUX switch sets the dGPU (Unverified for the Omen).
- **Virtual display** (Vibepollo or Apollo): a display that matches the client's resolution and refresh rate, so nothing gets scaled twice. It matters most on the Surface (below).

**What the user should check on the Omen (Windows, alice):**
- **Edition:** Settings → System → About, Home or Pro. Pro matters only for RDP.
- **GPUs:** Task Manager → Performance, which shows the iGPU and dGPU models. NVIDIA or Intel encoders can do 4:4:4, and AMD can't.
- **The OMEN Gaming Hub graphics mode:** Hybrid/Optimus versus discrete. The setting's name is Unverified.
- **The panel's resolution and the scaling percentage.**
- **The iPhone model:** Settings → General → About. It decides AV1 and 4:4:4 decoding.

## Tailnet behaviour

- **Direct.** Every candidate in the comparison except the Out row connects straight to the Omen's tailnet IP. Sunshine treats `100.64.0.0/10` as LAN ([network.cpp](https://github.com/LizardByte/Sunshine/blob/master/src/network.cpp)), so the default `origin_web_ui_allowed = lan` already admits tailnet devices. It also admits the home LAN, so scope the Windows Firewall rules (below).
- **MTU.** Tailscale's MTU is 1280. Moonlight's client library treats 100.x as *remote*, because CGNAT space isn't counted as private for this check. Remote IPv4 streams have their packet size capped at 1024 bytes "to avoid fragmentation", and IPv6 at 1184 ([Connection.c](https://github.com/moonlight-stream/moonlight-common-c/blob/master/src/Connection.c), [PlatformSockets.c](https://github.com/moonlight-stream/moonlight-common-c/blob/master/src/PlatformSockets.c)). With WireGuard's overhead, that fits under 1280, at home and away, with nothing to tune. Sunshine's troubleshooting page calls a lower MTU a "last resort" fix ([troubleshooting](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2troubleshooting.html)).
- **At home:** the phone and the Omen should get a direct Tailscale path over the LAN. The WireGuard layer costs a little phone CPU (Unverified how much).
- **Away, through DERP.** With CGNAT at home and often on mobile networks, the path may fall back to DERP. DERP "blindly forwards already-encrypted traffic" ([DERP](https://tailscale.com/kb/1232/derp-servers)), so Tailscale never sees the stream, but it is a Tailscale-run relay in the path. That's how the whole tailnet already works.
  - Moonlight's UDP video over DERP is a known weak spot for game streaming. Expect it to work at a lower bitrate, with stutters (Unverified, test it).
  - RustDesk and RDP run over TCP, which a relay handles more gracefully.
  - A **Tailscale Peer Relay** on a node with a public IP would replace DERP for this traffic. That needs Tailscale 1.86+, one open UDP port and a `tailscale.com/cap/relay` grant ([Peer Relays](https://tailscale.com/kb/1591/peer-relays)). homelab is behind the same CGNAT, so it can't be that node. Not needed for a trial.

## Launching Ludusavi-wrapped VNs

- **Desktop entry (start here).** Sunshine's default app list has "Desktop" ([app examples](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2app__examples.html)). Connect, then double-tap the VN's existing wrapped shortcut on alice's desktop. In VoidLink's absolute mode, a double-tap is a double-click at the finger. Nothing changes per VN, and Ludusavi's `--gui` dialogs (`--ask-downgrade`) show on the stream like any window.
- **One app entry per VN (optional).** Set the Command to the shortcut's full target: `"C:\Tools\ludusavi\ludusavi.exe" wrap --force --ask-downgrade --gui --name "<title>" -- "C:\Games\<Title>\<game>.exe"`. Set the Working Directory to the game folder (Sunshine defaults to the target's own folder, which here would be Ludusavi's). Leave Elevated off: nothing in the setup needs admin ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)). Sunshine follows the process it started. `ludusavi.exe` lives until the game exits and the backup is done, so ending the game should end the stream after the backup (Unverified). Pointing the Command at the `.lnk` itself is Unverified, so use the command.
- **Locale.** Streaming changes nothing in the session. The game runs in alice's console session with the system locale `ja-JP`, and Sunshine runs as a service but starts apps as the signed-in user.
- **HIGHDPIAWARE** is a per-exe flag in `HKCU` and isn't touched. A virtual display with its own scaling might change what a DPI-unaware VN sees (Unverified).
- **Two accounts.** Sunshine streams the console session, whoever is signed in. If guest is the one signed in, the stream shows guest. Sign in to alice only. The Sunshine service and its config are machine-wide.
- **Japanese text input.** Moonlight sends typed text as UTF-8 (`LiSendUtf8TextEvent`, [StreamView.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/StreamView.m)), so the iPhone's Japanese keyboard should type kana or kanji straight into a name-entry box. Whether a given engine accepts injected Unicode is Unverified. Few VNs need text input.

## Starting the laptop remotely

None of this is required. Booting into Windows and signing in to alice by hand is the baseline.

- **The tailnet first.** Tailscale on Windows, without unattended mode, "disconnects until a user logs in again" ([unattended](https://tailscale.com/kb/1088/run-unattended)). On the Omen it belongs to guest. So until follow-up 74, a phone away from home can't reach the Omen before someone signs in. It also can't reach it while only alice is signed in, if tailscaled is tied to guest's session (Unverified which applies). Follow-up 74 is a prerequisite for anything remote.
- **Wake-on-LAN.** Moonlight-based clients have a WoL button. Windows supports WoL from sleep (S3) and hibernate (S4), not from shutdown (S5) or fast startup, and Modern Standby wakes on a magic packet natively ([power states](https://learn.microsoft.com/en-us/windows/win32/power/system-power-states)). Wake over **Wi-Fi** depends on the laptop and its driver ([Microsoft Q&A](https://learn.microsoft.com/en-us/answers/questions/953869/does-modern-standby-window-11-os-support-wlan-s4-w?orderby=oldest)), Unverified on the Omen. A magic packet is a LAN broadcast and doesn't cross the tailnet. Away from home, something on the home LAN would have to send it, such as homelab over SSH (Unverified).
- **Default boot entry.** Each laptop dual-boots. WoL from hibernate resumes whatever was hibernated, but a cold boot goes to the default entry. If that's Linux, the phone finds `laptop-2`, not `desktop-pc`. Make Windows the default, or use GRUB's "saved" default. Which loader and default the Omen has is Unverified.
- **Auto sign-in to alice** with Sysinternals Autologon, or the registry `AutoAdminLogon`. The catches: the laptop then signs in on every boot for anyone holding it, the password is stored on the machine (as an LSA secret with Autologon), and the dev account needs a manual sign-out and switch. Not recommended for a laptop that travels.
- **Signing in through the stream.** Sunshine runs as a service. Whether it streams the lock screen and UAC prompts is Unverified. Vibepollo says its capture "auto-switches" so the login screen and UAC prompts are still captured ([README](https://github.com/Nonary/vibepollo)). Combined with unattended Tailscale, that would let the user sign in to alice from the phone. RustDesk, installed as a service, also works at the lock screen (Unverified on this build).

## The Surface

What adding `laptop-3` would take:
- **Install the same host,** pair the phone once, and add the Surface as a second host in VoidLink by `192.0.2.12`. Tailscale there is already unattended. The Surface's GPU is an iGPU (model Unverified). Intel encoders can do 4:4:4 HEVC on Tiger Lake and later, per the PR thread.
- **Resolution and aspect.** The panel is 2256×1504 (3:2) at 200%. A mirrored stream letterboxes a 3:2 desktop onto the phone. LeyLine, with `HIGHDPIAWARE`, draws a 1280×720 window that takes about 57% of the panel's width, so it's small on the phone. Full screen helps, if the game changes the display mode.
- **The better fix is a virtual display** (Vibepollo, or Apollo once it ships a fixed release) at 1920×1080 and 100% scaling, set as the only active display during the stream. A DPI-unaware VN then sees a normal 1080p screen, and `HIGHDPIAWARE` matters less. Whether a virtual display's scaling can be set per display, and how LeyLine behaves there, is Unverified. Upstream Sunshine has no virtual display driver of its own. Its `dd_*` options only reconfigure existing displays (`dd_resolution_option = auto` matches the client's resolution if the panel supports the mode) ([configuration](https://github.com/LizardByte/Sunshine/blob/master/docs/configuration.md)).
- **The second account** is `ShreyasJenner`. Streams would show whichever account is on the console, as on the Omen.

## Setup outline: recommended (Sunshine + VoidLink)

Steps only. The paste blocks come when this is set up.

1. **Check the Omen** (list above): GPU, graphics mode, panel resolution and scaling, and the iPhone model. Do follow-up 74 (Tailscale unattended) first if away-from-home use is wanted.
2. **Install Sunshine** v2026.914.233613 or newer stable, from the MSI ([getting started](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2getting__started.html)). It runs as a service by default. Open `https://localhost:47990` on the Omen and create the web UI login. Write `<SUNSHINE_WEB_UI_PASSWORD>` in the Playbook ([ADR 0001](../adr/0001-no-secrets-in-the-playbook.md)), with the real value in the password manager.
3. **Tailnet-only:**
   - Set `origin_web_ui_allowed = pc`, so the web UI only answers on the Omen itself.
   - Leave `upnp` disabled (the default).
   - Scope the Windows Firewall inbound rules for Sunshine's ports (base port 47989 and its offsets) to remote addresses `100.64.0.0/10`. Which rules the MSI creates is Unverified.
4. **Encoder settings:** leave `hevc_mode`/`av1_mode` at auto, and the encoder at auto (or force `nvenc`/`quicksync` if the wrong GPU is picked). Keep `native_pen_touch` enabled for VoidLink's native mode.
5. **On the iPhone,** buy VoidLink - Extreme ($1.99), add host `192.0.2.11`, and enter the PIN it shows in the web UI's PIN page on the Omen.
6. **VoidLink settings:**
   - Touch mode Absolute, with two-finger gesture passthrough on (for scroll).
   - Keyboard toggle on a three-finger tap.
   - Codec HEVC, YUV 4:4:4 on if offered, 60 fps (or 30 to save battery). Bitrate 20-40 Mbps at home, 5-10 away. Resolution as the Omen's panel.
   - Frame interpolation off.
7. **Play:** sign in to alice, connect to "Desktop", and double-tap a wrapped shortcut. Optionally, add an app entry per favourite VN (above).
8. **Record it:** Sunshine becomes a laptop-side setup recorded on the Omen's pages, not a homelab service. Where it lives in the Playbook is a later decision.

## Setup outline: runner-up (RustDesk direct IP)

1. Install RustDesk 1.5.3 (2026-11-09) on the Omen's Windows as a service ([releases](https://github.com/rustdesk/rustdesk/releases)).
2. In Settings → Security, turn on "Enable direct IP access" (port 21118). Set a permanent password, `<RUSTDESK_PASSWORD>` in the Playbook. Scope the firewall rule for TCP 21118 to `100.64.0.0/10`. The client setting behind the toggle is `direct-server`, with `direct-access-port` defaulting to 21118 ([advanced settings](https://rustdesk.com/docs/en/self-host/client-configuration/advanced-settings/)).
3. On the iPhone, install RustDesk (free; 1.5.3; the listing declares coarse location, device ID and usage data for analytics, not linked to you, [App Store](https://apps.apple.com/us/app/-/id1581225015), 2026-11-28). Type `192.0.2.11` in the ID field. Whether the iOS app still contacts RustDesk's public server for anything when connecting by IP is Unverified.
4. Switch to Touch mode. In Display settings, turn on "True color (4:4:4)" and set quality to best.
5. Launch VNs from the desktop shortcuts, as with option A.

## Other candidates

- **Vibepollo** (GPL-3.0, 1 699 stars, 141 open). Stable 2.18.9 (2026-11-19), with nightly pre-releases up to 2.23.6 (2026-11-28) that ship a `VibepolloSetup.exe`. It's an Apollo fork. Its features: a virtual display per client (up to four by default), native-resolution streaming, Playnite integration, RTSS frame capping, and lock-screen and UAC capture ([README](https://github.com/Nonary/vibepollo)). Its sibling **Vibeshine** (609 stars) is the same author's Sunshine fork. Whether Vibepollo has the CVE-2026-32253 fix is Unverified, so check its changelog first.
- **Apollo** (GPL-3.0, 11 722 stars, 351 open, last push 2026-05-21). It brought the virtual display (SudoVDA), client permissions and clipboard sync ([README](https://github.com/ClassicOldSong/Apollo)).
  - Its releases stop at v0.4.6 (2025-07-13) and v0.4.7-alpha.1 (2025-08-12) ([releases](https://github.com/ClassicOldSong/Apollo/releases)).
  - The v0.4.6 notes said to update "before August 19th" because the original SudoVDA signature expired.
  - In May 2026, the backport of Sunshine's fix for a **critical** client-certificate bypass (GHSA-ph75-mgxh-mv57, fixed upstream in v2026.516.143833) was merged, but no release has been built since ([PR #1496](https://github.com/ClassicOldSong/Apollo/pull/1496)).
  - Its companion client Artemis is Android-only.
  - Don't install it until a release ships.
- **Foundation Sunshine** (AlkaidLab) and **LuminalShine** are other Sunshine forks, met in passing. VoidLink's microphone redirection needs Foundation Sunshine ([App Store](https://apps.apple.com/us/app/voidlink-extreme/id6755103808)). Neither is needed here, and neither was researched.
- **VoidLink (non-Extreme)** is the same app, listed as a utility for mainland China, South Korea and Vietnam ([README](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm)). Use Extreme.
- **Windows RDP.** A PC can host only on Pro, Enterprise, Education or Server editions ([Enable Remote Desktop](https://learn.microsoft.com/en-us/windows-server/remote/remote-desktop-services/remotepc/remote-desktop-allow-access)). Windows App on iOS is free, from Microsoft. Its minimum iOS version differs by region listing ([App Store](https://apps.apple.com/in/app/windows-app-mobile/id714464092)).
  - A client edition of Windows allows one interactive session, so connecting locks the console (Unverified on 26H2).
  - Direct 3D 9 VNs inside an RDP session are Unverified.
  - It can't share a session with Sunshine.
- **Steam Link** (free, 1.4.5) needs "a computer running Steam" on the same local network ([App Store](https://apps.apple.com/us/app/steam-link/id1246969117)). Steam runs only signed in to a Steam account, which fails the vendor-account dealbreaker, even though non-Steam games can be added. Whether Remote Play away from home relays through Valve is Unverified.
- **Parsec** uses its own STUN server (`stun.parsec.app`), and its relay is an enterprise product ([connectivity](https://support.parsec.app/hc/en-us/articles/32381460716180-Parsec-Connectivity-Requirements)). The client requires a Parsec account (Unverified here). Contrast only.
- **Chrome Remote Desktop** needs outbound UDP, TCP 443 and STUN on 3478 ([help](https://support.google.com/chrome/answer/1649523)). It's set up through a Google account (Unverified here). Contrast only.
- **VNC** (any server plus a free iOS viewer) wasn't researched. It has no hardware video codec path, so text over a stream would be lossless but slow.

## Open questions: what the trial must check

- The Omen's GPU, graphics mode (MUX), panel resolution, Windows edition and system locale.
- The iPhone model: does VoidLink offer 4:4:4 and AV1 on it?
- Does Sunshine pick the GPU that drives the panel, and does 4:4:4 actually negotiate (the stats overlay)?
- VoidLink: the label of the two-finger scroll passthrough setting, and whether scroll opens the backlog in LeyLine and one Ren'Py and one KiriKiri VN.
- Right-click by long press in those VNs: does a 0.65 s hold feel workable, or does Native mode's touch work better?
- Ludusavi app entries: does the stream end only after the backup, and does `--ask-downgrade --gui` show on the stream?
- Away from home on mobile data: direct or DERP (`tailscale status` on the Omen), and does Moonlight's UDP stream hold up over DERP at 5-10 Mbps?
- Does Sunshine stream the lock screen (for signing in from the phone), once Tailscale is unattended?
- Battery drain on the phone over 30 minutes at 60 fps versus 30 fps.
- RustDesk (if the runner-up is tried): sharpness with True color on iOS, and whether connecting by IP stays off RustDesk's servers.
- Vibepollo: whether its current release includes the CVE-2026-32253 fix, before it's used on the Surface.

## Brief

1. **Where will it be used?** Mostly at home on the same Wi-Fi. It should also work away from home over the tailnet. Reliability through DERP is a criterion, not a must-have.
2. **Which laptop is the source?** The Omen's Windows. Note what adding the Surface would take.
3. **Which Windows account?** alice only.
4. **What interaction is needed?** Full interaction from the iPhone is a must-have. In the user's words: "I should be able to interact with the visual novels from my iphone". Touch only, no controller.
5. **Vendor accounts and relays?** A vendor account or vendor relay in the stream path is a dealbreaker. Open source is strongly preferred. Proprietary tools only as contrast.
6. **Candidates?** Sunshine and Apollo (with successors and forks), Moonlight and its iOS forks, RustDesk, Windows RDP with Windows App, Steam Remote Play / Steam Link, and Parsec and Chrome Remote Desktop as contrast, plus anything else found. Native iOS VN ports are out of scope.
7. **Display?** Letterboxing is fine. Sharp text comes first.
8. **Starting the laptop?** Starting it by hand is OK. List the remote-start options.
9. **Cost?** Free, or a one-off iOS app of up to about $10. No subscription.
10. **Criteria, in weight order?** (1) Text sharpness, (2) direct-touch ergonomics, (3) direct over the tailnet at home and away, (4) setup and upkeep on the laptop, (5) battery and heat on the phone and laptop, (6) latency.
11. **Done when?** A pick and a runner-up, each with a setup outline. A trial install decides.
12. **Touch style?** Direct touch-to-click is preferred, with trackpad mode as a fallback.

Round 2 (2026-11-28, after the first findings):

13. **Pick and runner-up?** Sunshine (or a fork) + VoidLink is the setup to trial. RustDesk is the runner-up, only if VoidLink disappoints.
14. **Which iPhone?** iPhone 17 Pro Max, on iOS 27.2.1 (user, 2026-11-28). Whether it decodes HEVC 4:4:4 and AV1 in hardware is for round 2 to confirm.
15. **The Omen's hardware?** Read with a read-only PowerShell block on the Omen, as the trial's first step there.
16. **The Surface?** **In scope, and it will be used more than the Omen.** This reverses Q2. Read on the Surface itself on 2026-11-28 (`Win32_ComputerSystem`, `Win32_VideoController`, `Win32_OperatingSystem`): Surface Laptop 5, Intel Core i7-1265U (12th gen), Intel Iris Xe Graphics (driver 32.0.101.7085), panel at 2256×1504, Windows 11 Pro. It needs a second research round: virtual-display hosts (Vibepollo, Apollo, or Sunshine with a standalone virtual display driver), 4:4:4 on Iris Xe, and how a DPI-unaware VN behaves on a virtual display.
17. **Signing in from the phone?** Not in the trial. Starting the laptop by hand stays the baseline. Follow-up 74 (the Omen's Tailscale in unattended mode) is done before any away-from-home test on the Omen. The Surface's Tailscale is already unattended.
18. **DERP away from home?** Accept possible stutter over DERP. No Peer Relay for now. Revisit only if the away test is bad.
19. **Where it lives in the Playbook?** Its own service page, `docs/services/sunshine.md` (or the fork's name), with the laptop as Host, `tailnet-only` Exposure, and the VoidLink setup under "How it's set up". Written at install time.
20. **Research finished?** Not yet. Q16 needs another round before the trial.
