# Research: playing visual novels on the iPhone, streamed from a laptop

```
Question:   How can visual novels running on the Surface's Windows (account alice), and also on the HP Omen's,
            be played from the iPhone with full touch interaction and sharp text, direct over the
            tailnet, at home and away? Pick one setup and a runner-up, with a virtual display on the Surface.
Researched: 2026-11-28 (rounds 1 and 2), from GitHub repos (READMEs, source, releases, commits, PRs, advisories)
            and the GitHub API, App Store listings, official docs (Sunshine, Tailscale, Microsoft Learn, RustDesk),
            Intel's media-driver feature tables and ARK, and Apple's iPhone 17 Pro Max tech specs. No access to
            the laptops or the iPhone. Wake-on-LAN: 2026-12-21, from Microsoft Learn's Surface pages and
            VoidLink's source.
Fits:       Upstream Sunshine on the Surface's Windows with the Virtual Display Driver switched on only during a
            stream, streaming alice's session, and VoidLink on phone; tailnet-only (Windows Firewall scoped
            to the tailnet, the phone connects to 192.0.2.12). The Omen runs the same Sunshine. Nothing on
            homelab.
```

**Trial, 2026-11-28 (follow-up 84):** the recommended setup works, with one change. The VDD stays enabled and inactive between streams, instead of being switched on by a prep command (§ Trial result). It's set up on the [Sunshine](../services/sunshine.md) page.

No streaming or remote-play service exists. VNs (DRM-free GOG/JAST titles on Japanese engines, Ren'Py, KiriKiri and others) are installed in `C:\Games` on two dual-boot Windows laptops. The **Surface** (`laptop-3`, `192.0.2.12`) is the main one and will be used more than the Omen (Brief Q16). It's a Surface Laptop 5 with an Intel Core i7-1265U (12th gen, Alder Lake-U), Intel Iris Xe Graphics (driver 32.0.101.7085), a 2256×1504 (3:2) panel at 200% scaling, and Windows 11 Pro (build 26300, 26H2). All of that was read on the Surface on 2026-11-28. The **HP Omen** (`desktop-pc`, `192.0.2.11`) is the second laptop. Its GPU, Windows edition and panel are unknown. Each laptop also boots Linux, so its Windows side is often off. Every VN is started from a desktop shortcut that runs `ludusavi wrap --force --ask-downgrade --gui --name "<title>" -- <game.exe>`, and the saves sync to homelab through [Syncthing](../services/syncthing.md) ([research](game-save-sync.md)). VNs live in bob's leisure account `alice`. Each laptop also has a dev account (`ShreyasJenner` on the Surface, `guest` on the Omen). Both laptops' system locale is `ja-JP`, verified on the Surface and Unverified on the Omen. On the Surface, `LeyLine.exe` needs `HIGHDPIAWARE` ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)). Every device is on the tailnet, the iPhone 17 Pro Max (`phone`, iOS 27.2.1) included. Home internet is behind CGNAT, and the default Exposure is tailnet-only ([ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md)). Tailscale on the Surface is already unattended, owned by alice ([Tailscale](../services/tailscale.md)). On the Omen it isn't yet (follow-up 74). Rounds 1–3 ran nothing on a laptop or the iPhone. What the trial found is in § Trial result.

Repo numbers are from the GitHub API or the repo's page on 2026-11-28 unless dated otherwise. "Open" is GitHub's `open_issues_count`, which counts PRs too. Sunshine's repo moved from `LizardByte/Sunshine` to [`SunshineStream/Sunshine`](https://github.com/SunshineStream/Sunshine), and the old URL redirects.

## Summary

1. **Recommended on the Surface: upstream Sunshine + the Virtual Display Driver (VDD), switched on only during a stream, + VoidLink on the iPhone in Absolute touch mode.**
   - [Sunshine](https://github.com/SunshineStream/Sunshine) (GPL-3.0, 44 033 stars, 176 open). Latest stable is v2026.914.233613 (2026-09-15), with nightly pre-releases up to v2026.1128.53041 (2026-11-28) ([releases](https://github.com/SunshineStream/Sunshine/releases)). It carries every 2026 security fix: the critical CVE-2026-32253 from v2026.516.143833, and five September advisories from v2026.906.222525 ([advisories](https://github.com/SunshineStream/Sunshine/security/advisories)).
   - [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) by MikeTheTech (MIT, 10.7k stars). It's an IddCx virtual monitor, signed through SignPath. `winget` installs its VDD Control app, which then installs the driver (trial). Latest release 25.7.23 (2025-07-23), last commit 2026-06-22.
     - Sunshine has no virtual display of its own. It's told to capture the VDD (`output_name`) and to make it the only active display during a stream (`dd_configuration_option = ensure_only_display`).
     - A prep command enables the VDD at stream start and disables it afterwards, so outside a stream the Surface has just its panel ([configuration](https://github.com/SunshineStream/Sunshine/blob/master/docs/configuration.md)). **The trial showed this doesn't work:** Sunshine switches displays before the prep command runs. The VDD now stays enabled, inactive under "PC screen only" (§ Trial result).
   - **Virtual display at 1920×1080, 100% scaling.** A DPI-unaware VN then sees a plain 1080p screen. A 1280×720 window fits, with no 200% bitmap stretch, and the 16:9 picture fills the phone's height with bars at the sides.
   - **Text sharpness: HEVC 4:4:4 from QuickSync on Iris Xe.** Intel lists 4:4:4 input (AYUV 8-bit, Y410 10-bit) for HEVC hardware encode on the Tiger Lake/Alder Lake media engine. That engine has no AV1 encode ([media-driver](https://github.com/intel/media-driver/blob/master/docs/media_features.md)). Sunshine probes 4:4:4 per codec at startup. VoidLink's "YUV 4:4:4" toggle asks for HEVC 4:4:4 and falls back to ordinary HEVC if the PC doesn't offer it. Whether the iPhone decodes 4:4:4 in hardware is Unverified (Apple doesn't document it). The trial's stats overlay settles it.
   - [VoidLink](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm) ("VoidLink - Extreme", $1.99 one-off, GPL-3.0, 1.2k stars, release 3.5.14 on 2026-11-04) handles touch as in round 1. A tap clicks at the finger, a 0.65 s hold is a right-click, a two-finger drag is the mouse wheel (the backlog), and a multi-finger tap opens the keyboard.
   - **The Omen uses the same Sunshine.** One setup on both laptops, and the VDD there is optional (§ The Omen).
2. **Second choice for the Surface: Vibepollo + VoidLink**, if the VDD and prep-command route turns out fiddly. [Vibepollo](https://github.com/Nonary/vibepollo) has a virtual display built in: one per client, with a scale setting, removed or kept after the stream, and lock-screen/UAC capture.
   - **It does include the CVE-2026-32253 fix.** Its `crypto.cpp` at stable tag 2.18.9 no longer accepts `X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY`, which is the whole of the upstream fix ([upstream commit 888a6bb](https://github.com/SunshineStream/Sunshine/commit/888a6bb)). The change arrived with "Merge upstream Sunshine changes into Apollo" (2026-05-28) ([history](https://github.com/Nonary/vibepollo/commits/master/src/crypto.cpp)).
   - **What holds it back:**
     - It lacks the exact-certificate check that Sunshine added in September 2026 for GHSA-6jvv-jqr7-m6m3 (CVE-2026-111044, High, needs a previously paired client's key). Whether the other September fixes are in is Unverified.
     - It's "approximately 99%" AI-generated, by its own README.
     - It ships nightlies almost daily.
     - Its daily Windows installers are unsigned ([daily pre-releases](https://github.com/Nonary/vibepollo/blob/master/docs/daily-prereleases.md)).
3. **Runner-up client: RustDesk with direct IP access over the tailnet, in Touch mode** (unchanged from round 1). It's free and open source (AGPL-3.0), and it needs no rendezvous server or account when you connect by IP. A tap is a left-click, a long tap a right-click, and a three-finger vertical drag is the mouse wheel. It has a "True color (4:4:4)" option. It runs over TCP, which copes better with a path through DERP, but expect softer motion and more latency (Unverified until the trial).
4. **Free fallback client: upstream Moonlight for iOS.** Its last App Store version is 9.0.2 (2024-02-26) ([App Store](https://apps.apple.com/us/app/moonlight-game-streaming/id1000551566)). Its Absolute mode has no scroll gesture and no right-click other than the long press, and it has no 4:4:4 option.
5. **Windows RDP with Windows App on iOS** is now possible on the Surface, because it runs Windows 11 Pro. It locks the console session, it's closed source, and direct touch has no listed scroll gesture. Third choice at most.
6. **Out:**
   - **Apollo:** still no release with the CVE fix. Its last release is v0.4.7-alpha.1 (2025-08-12), and the fix sits unreleased in its source ([PR #1496](https://github.com/ClassicOldSong/Apollo/pull/1496)).
   - **Foundation Sunshine:** its `master` still accepts the error the CVE fix removed.
   - **Vibeshine:** the same author and the same security gap as Vibepollo, so nothing to gain.
   - **Steam Link/Remote Play, Parsec and Chrome Remote Desktop:** they need vendor accounts.

## Comparison

Criteria are in the brief's weight order. "Dealbreakers" means: no vendor account or vendor relay in the stream path, and no subscription. Rows are for the Surface unless they say otherwise.

| | 1. Text sharpness | 2. Direct touch | 3. Tailnet, home and away | 4. Setup and upkeep on the laptop | 5. Battery and heat | 6. Latency | Dealbreakers | Open source |
|---|---|---|---|---|---|---|---|---|
| **A. Sunshine + VDD + VoidLink** (recommended) | 1920×1080 virtual display at 100%; HEVC 4:4:4 from QuickSync if the phone decodes it (Unverified); no AV1 encode on Iris Xe | Tap = click at finger, hold = right-click, two-finger drag = wheel, multi-finger tap = keyboard | UDP; Moonlight caps packets at 1024 B for 100.x, under Tailscale's 1280 MTU; DERP path Unverified | Two installs (Sunshine MSI, VDD via winget), a few config lines and a prep command; stable releases, all 2026 advisories fixed | Fixed-function encoder on a 15 W chip; panel off during the stream; phone hardware decode | Lowest | Pass ($1.99 one-off) | Yes (GPL-3.0, MIT driver) |
| **B. Vibepollo + VoidLink** (second choice) | As A, with the virtual display and its scale set by the streamer | As A | As A | One installer, virtual display built in; nightly cadence, AI-generated, lacks the Sept 2026 cert fix | As A | As A | Pass | Yes (GPL-3.0) |
| **C. Sunshine without a virtual display + VoidLink** (the Omen's default; Surface baseline) | Mirrors the panel: on the Surface a 3:2, 200% desktop letterboxed on the phone, small VN window | As A | As A | One install | As A, panel stays on | As A | Pass | Yes |
| **D. RustDesk direct IP** (runner-up client) | "True color (4:4:4)" option; codec quality on iOS Unverified | Touch mode: tap = left, long tap = right, one-finger move = drag, three-finger vertical = wheel | TCP 21118 to the tailnet IP; no rendezvous server | Install, enable direct IP access, set a password | Unverified | Higher than A (Unverified) | Pass (free) | Yes (AGPL-3.0) |
| **E. Sunshine + upstream Moonlight** | HEVC; no 4:4:4 setting | Tap = click at finger, hold = right-click; **no scroll** in Absolute mode | As A | As A | As A | As A | Pass (free) | Yes |
| **F. RDP + Windows App** | RDP graphics, resolution follows the client; codec details for iOS Unverified | Direct touch: tap = left, hold = right; wheel only in Mouse pointer mode | TCP/UDP 3389 to the tailnet IP | Surface has Pro; locks the console | Unverified | Medium | Pass (free) | No |
| **Apollo** (original) | As B | As A | As A | No release with the CVE fix | | | Pass | Yes, but no maintained releases |
| **Foundation Sunshine** | As B (Zako virtual display) | As A | As A | Vulnerable check still in `master`; docs mainly Chinese | | | Pass | Yes (GPL-3.0) |
| **Steam Link** | | | Remote Play outside home Unverified | Steam on the laptop | | | **Fails**: Steam account | No |
| **Parsec, Chrome Remote Desktop** | | | Vendor signalling (STUN/TURN) | | | | **Fail**: vendor account | No |

## The streamer on the Surface: virtual display options

What the virtual display solves: the panel is 2256×1504 at 200%, so a mirrored stream is a 3:2 desktop where a DPI-unaware VN sees a 1128×752 screen. LeyLine's 1280×720 window didn't fit until `HIGHDPIAWARE` was set ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)). A 16:9 virtual display at 100% gives the VN a normal screen, and the stream a picture shaped like the game.

**Upstream Sunshine + VDD (recommended).**
- **Sunshine's display options** reconfigure an existing display; they don't create one ([configuration](https://github.com/SunshineStream/Sunshine/blob/master/docs/configuration.md)):
  - `output_name` picks the display by the `device_id` that Sunshine logs at startup. The doc's own example lists IDD virtual displays among the devices.
  - `dd_configuration_option = ensure_only_display` activates that display and disables all others for the stream.
  - `dd_resolution_option = auto` sets the client's resolution. It needs "Optimize game settings" on the client, which VoidLink passes as `optimizeGameSettings`.
  - `dd_config_revert_delay` (default 3000 ms) reverts after the app closes or the last session ends. `dd_config_revert_on_disconnect` reverts on disconnect instead.
- **The driver.** VDD is a fork of Microsoft's IddCx sample, MIT-licensed, "officially signed" since 24.12.24 and signed through SignPath. Test signing is needed only for ARM64 on 24H2+ ([README](https://github.com/VirtualDrivers/Virtual-Display-Driver), [releases](https://github.com/VirtualDrivers/Virtual-Display-Driver/releases)).
  - **Install:** `winget install --id=VirtualDrivers.Virtual-Display-Driver -e`, or its Virtual Driver Control app. The trial found that the winget package *is* the control app (a portable zip). The driver is installed from the app, which has to be started from its package folder ([Sunshine](../services/sunshine.md#virtual-display-driver)).
  - **Modes:** resolutions and refresh rates are in `C:\VirtualDisplayDriver\vdd_settings.xml`.
  - **Caveat:** its README says to uninstall it before major GPU driver updates, or risk black screens.
  - **Windows 11 26H2:** none of its pages mention 25H2 or 26H2, so compatibility is Unverified. HDR builds need 23H2+.
  - **Maintenance:** the last release is 25.7.23 (2025-07-23) and the last commit 2026-06-22, so it's maintained but slow.
- **Only during a stream.** Sunshine's `global_prep_cmd` runs a `do` command before every app and an `undo` after, optionally elevated, and aborts the launch if one fails ([configuration](https://github.com/SunshineStream/Sunshine/blob/master/docs/configuration.md)). `pnputil /enable-device <instance ID>` and `/disable-device <instance ID>` exist since Windows 10 2004 ([PnPUtil](https://learn.microsoft.com/en-us/windows-hardware/drivers/devtest/pnputil-command-syntax)). VDD's own `Community Scripts` include `toggle-VDD.ps1`, `virtual-driver-manager.ps1` (enable/disable/status), `changeres-VDD.ps1` and `scale-VDD.ps1`, which the README calls not kept up to date ([scripts](https://github.com/VirtualDrivers/Virtual-Display-Driver/tree/master/Community%20Scripts)). Whether Sunshine applies its `dd_*` display change before or after the prep command runs is Unverified, which makes it the trial's first check. (The trial answered it: before, so the fallback below is what's in use.) The fallback is to leave the VDD enabled all the time and let `ensure_only_display` switch the panel off for the stream, at the cost of an extra, empty extended monitor during normal use.
- **SudoVDA standalone** isn't an option. It has no releases or installer, its last commit was 2025-04-14, and it has 255 stars ([repo](https://github.com/SudoMaker/SudoVDA)). It lives inside Apollo and Vibepollo.

**Vibepollo** (GPL-3.0, 1.7k stars, 141 open on 2026-11-28 per round 1).
- **Releases:** stable 2.18.9 (2026-11-19), with nightlies up to 2.23.6 (2026-11-28) ([releases](https://github.com/Nonary/vibepollo/releases)).
- **Virtual display:** it uses its own "Vibepollo Display Driver", with the bundled SudoVDA as rollback (`dd_use_sunshine_virtual_display_driver`). By default it creates one virtual display per client on Windows 11 (`virtual_display_mode = per_client`; Windows 10 defaults to the physical display). `dd_activate_virtual_display` makes it the only active display at stream start ([configuration](https://github.com/Nonary/vibepollo/blob/master/docs/configuration.md)).
- **Scaling:** `dd_virtual_display_scale` keeps the scale you chose for that virtual display, or sets a percentage "without changing the requested pixel resolution".
- **After the stream:** the virtual display is kept between streams unless `dd_remove_virtual_display_after_restore` is set.
- **Signing:** the stable MSI and its display-driver catalog are signed through SignPath ([signpath README](https://github.com/Nonary/vibepollo/tree/master/docs/signpath)). The daily builds are "unsigned" ([daily pre-releases](https://github.com/Nonary/vibepollo/blob/master/docs/daily-prereleases.md)). Whether 2.18.9 installs without a trust prompt on 26H2 is Unverified.
- **Install:** replace any existing Sunshine before installing it, because only one streamer runs at a time ([README](https://github.com/Nonary/vibepollo)).
- **Security:**
  - **CVE-2026-32253 (GHSA-ph75-mgxh-mv57), critical, patched upstream in v2026.516.143833.** Fixed in Vibepollo (Summary, item 2).
  - **GHSA-6jvv-jqr7-m6m3 (CVE-2026-111044), High, patched upstream in v2026.906.222525.** Sunshine's fix added an exact `X509_cmp` match against the stored certificate ([commit 4d76884](https://github.com/SunshineStream/Sunshine/commit/4d76884)). Vibepollo's `crypto.cpp` doesn't have it, and whether its Apollo-style certificate store is affected is Unverified.
  - **The other four September advisories** need a paired client. They cover input packet validation, the pairing PIN and an ENet DoS. Their status in Vibepollo is Unverified.

**Vibeshine** (609 stars) is the same author's Sunshine-based twin, with the same virtual display driver and the same release train (stable 2.18.9 on 2026-11-19) ([README](https://github.com/Nonary/vibeshine)). Its `crypto.cpp` has the CVE fix and lacks the September exact-match check, as Vibepollo does. It offers nothing over Vibepollo here.

**Apollo** (11 722 stars, last push 2026-05-21). Still out. Its newest release is v0.4.7-alpha.1 (2025-08-12), and the CVE backport (#1496, a two-line removal) is merged but unreleased ([releases](https://github.com/ClassicOldSong/Apollo/releases), [PR #1496](https://github.com/ClassicOldSong/Apollo/pull/1496)).

**Foundation Sunshine** ([AlkaidLab/foundation-sunshine](https://github.com/AlkaidLab/foundation-sunshine), GPL-3.0, about 8.4k stars, releases up to 2026-11-28). It bundles the "Zako" virtual display driver and is VoidLink's partner host (microphone redirection). Its `master` `crypto.cpp` still has `case X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY` in the verify callback, which is exactly what the CVE fix removed. Whether another check compensates is Unverified, so it's out. Its docs are mainly in Chinese.

## Text sharpness on Iris Xe

- **4:4:4 encode.** Intel's media-driver tables list HEVC hardware encode input formats for TGLx (Tiger Lake, Rocket Lake, Alder Lake-S/P/N, Raptor Lake) as `NV12/YUY2/AYUV/RGB` (8-bit) and `P010/Y210/Y410/RGB` (10-bit). AYUV and Y410 are 4:4:4. That holds for both the low-power VDEnc path and the PAK+shader path ([media_features.md](https://github.com/intel/media-driver/blob/master/docs/media_features.md), [platforms](https://github.com/intel/media-driver/blob/master/README.md)). The i7-1265U is Alder Lake-U. These tables are for the Linux driver; the Windows driver is assumed to expose the same hardware (Unverified).
- **Sunshine's side.**
  - **Profiles:** for 4:4:4, the QuickSync encoder uses HEVC profile `rext`, and H.264 `high_444p`. It encodes with `low_power = 1` by default, that is VDEnc, unless `qsv_slow_hevc` is on ([video.cpp](https://github.com/SunshineStream/Sunshine/blob/master/src/video.cpp)).
  - **Probing:** at startup it test-encodes 4:4:4 per codec and only advertises `SCM_HEVC_REXT8_444` if that works ([nvhttp.cpp](https://github.com/SunshineStream/Sunshine/blob/master/src/nvhttp.cpp)).
  - **Earlier reports:** in the PR #2533 thread, one Tiger Lake user saw logs claim 4:4:4 while the stream wasn't. PR #3029 later made Sunshine skip 4:4:4 codecs that QSV doesn't really support ([PR #2533](https://github.com/LizardByte/Sunshine/pull/2533)). So the stats overlay, not the log, is the proof.
- **AV1.** Not on this laptop. The TGLx column has AV1 **decode** (8- and 10-bit) but no AV1 encode ([media_features.md](https://github.com/intel/media-driver/blob/master/docs/media_features.md)). VoidLink also greys out 4:4:4 when AV1 is the chosen codec ([SettingsSwiftUI.swift](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/ViewControllers/SettingsSwiftUI.swift)). HEVC is the codec.
- **Load and heat.** QuickSync's VDEnc is fixed-function hardware, so encoding a 1080p60 desktop should cost little CPU. The i7-1265U's base power is 15 W, with 55 W maximum turbo ([ARK](https://www.intel.com/content/www/us/en/products/sku/226258/intel-core-i71265u-processor-12m-cache-up-to-4-80-ghz/specifications.html)). The real draw, the fan and whether 4:4:4 costs more than 4:2:0 are Unverified. Plug the Surface in for long sessions. With `ensure_only_display`, the panel is off during the stream, which saves its power.
- **Bitrate.** VN screens are mostly static. Try 20-40 Mbps at home and 5-10 away (Unverified). Moonlight's slider goes to 150 Mbps.
- **Resolution.** Stream at the virtual display's resolution, 1920×1080. Streaming more pixels than the game draws adds nothing.

## The iPhone 17 Pro Max

- **Display:** 2868×1320 at 460 ppi, ProMotion up to 120 Hz ([tech specs](https://support.apple.com/en-us/125091)).
- **AV1:** Apple's specs list "Supported formats include HEVC, H.264, AV1, and ProRes" for video playback. VoidLink offers AV1 only when `VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)` is true ([MainFrameViewController.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/ViewControllers/MainFrameViewController.m)). AV1 doesn't matter here, because the Surface can't encode it.
- **HEVC 4:4:4 (Range Extensions): Unverified.** Apple documents no RExt or 4:4:4 decode support for iPhones, and Apple's developer forums have no answer to it.
- **What VoidLink does:**
  - **The toggle:** its "YUV 4:4:4" toggle isn't gated by the device; it's only disabled while streaming or with AV1.
  - **What it asks for:** with it on and codec Auto/HEVC, VoidLink asks only for `VIDEO_FORMAT_H265_REXT8_444` (plus H.264 4:4:4). It then asks VideoToolbox for a `444YpCbCr8BiPlanar` output buffer ([VideoDecoderRenderer.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Stream/VideoDecoderRenderer.m)).
  - **The fallback:** if the PC doesn't advertise HEVC 4:4:4, the negotiation falls back to plain HEVC ([RtspConnection.c](https://github.com/TrueZhuangJia/voidlink-c/blob/master/src/RtspConnection.c)).
  - **Its tip:** it recommends also enabling "SDR Performance Workaround" with 4:4:4. That switches the request to 10-bit 4:4:4, which the Iris Xe also encodes (Y410).
  - **The proof:** the stats overlay names the format ("HEVC YUV444") ([Connection.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Stream/Connection.m)).
- **If 4:4:4 decodes in software or stutters,** turn the toggle off. HEVC 4:2:0 at a higher bitrate is the fallback.

## DPI-unaware VNs on a virtual display

- **What Windows does:**
  - **DPI-unaware apps** "render at a fixed DPI value of 96 (100%)". On a display above 100%, "Windows will stretch the application bitmap", and screen-size queries are answered "as if the screen were in 96 DPI units" ([High DPI on Windows](https://learn.microsoft.com/en-us/windows/win32/hidpi/high-dpi-desktop-application-development-on-windows)).
  - **At 100%:** nothing is stretched or virtualized.
  - **Per display:** DPI-unaware apps are stretched per display ("All displays are 96 DPI").
  - **System-DPI-aware apps** keep the primary display's DPI "at the time the current user session was started" and are stretched elsewhere.
- **So on a 1920×1080 virtual display at 100%,** LeyLine (Direct3D 9, 1280×720 window) sees 1920×1080 and fits, and `HIGHDPIAWARE` changes nothing there. The flag only tells Windows not to stretch, and at 100% there's no stretch. **Keep the flag.** It's needed whenever LeyLine runs on the panel at 200%, and it's a per-exe value in alice's `HKCU` that the stream doesn't touch. How LeyLine behaves on the virtual display is a trial check.
- **Scaling on the virtual display.**
  - **Where it's set:** Windows keeps a scale per display. On the first stream, open Settings → System → Display while streaming, pick the virtual display and set 100%. It should be remembered for that display identity, which is why the VDD's identity must stay stable (Unverified).
  - **Per user:** whether the setting is per user, so alice's and ShreyasJenner's could differ, is Unverified.
  - **Scripted:** VDD's `scale-VDD.ps1` can set it.
  - **Vibepollo:** it has `dd_virtual_display_scale` for this.
  - **Default:** a new virtual display at 1920×1080 may default to 100% or 125% (Unverified).
- **Which resolution for the phone.** The phone is 19.5:9, so a 16:9 picture at full height (1320 px) is 2347 px wide, about 82% of the screen, with bars at the sides.
  - **16:9 at 1920×1080 (recommended):** the VN fills the virtual display, and the phone scales it up about 1.22× to full height.
  - **Phone-shaped (2868×1320, or 1920×884):** the desktop fills the phone, but a 16:9 VN still shows bars, now inside the stream, at 100% scaling with small desktop text. It only helps for desktop work such as Ludusavi's dialogs.
  - **2560×1440:** a 1280×720 windowed VN would be smaller. Use it only for VNs that draw at 1440p.
  - **Run VNs full screen.** If a VN switches the display mode in full screen (to 1280×720, say), the VDD needs that mode in `vdd_settings.xml`, so add 1280×720 there too (Unverified per engine).
- **The physical panel during the stream.** With `ensure_only_display` (or Vibepollo's `dd_activate_virtual_display`), the panel is switched off for the stream and restored after the revert delay. Windows moves the desktop and open windows onto the virtual display. A VN already open on the panel is moved too. Starting VNs after connecting avoids a mode change under a running Direct3D 9 game (Unverified how LeyLine copes). Closing the lid follows the Windows lid action, by default sleep, so keep the lid open, or set "When I close the lid → Do nothing" on power (Unverified on the Surface).

## Two accounts on the Surface

- **Which session is captured.** The Sunshine service runs as SYSTEM and launches `sunshine.exe` into the **active console session**. On `WTS_CONSOLE_CONNECT` it restarts it there ([sunshinesvc.cpp](https://github.com/SunshineStream/Sunshine/blob/master/tools/sunshinesvc.cpp)).
  - **After fast user switching to ShreyasJenner,** the stream shows ShreyasJenner's desktop, and apps start as ShreyasJenner.
  - **A disconnected session isn't captured.** alice must be the signed-in, active account.
- **Machine-wide:** the Sunshine service, its config, its paired devices, its app list, the VDD and the prep commands. A paired phone can therefore open a "Desktop" stream of whichever account is on the console, the dev account included. Sign out of ShreyasJenner, or switch back to alice, before streaming.
- **Per user:** `HIGHDPIAWARE` and alice's display settings are in alice's profile. Vibepollo's virtual-display layout is restored per login, and its README notes the one case it can't restore: a user logout.
- **Tailscale** on the Surface is unattended and owned by alice, so the tailnet stays up whichever account is signed in, or none ([unattended](https://tailscale.com/kb/1088/run-unattended)).

## Touch mapping per client

What a VN needs: a tap to advance and pick choices, a right-click (hides the text box or opens the menu in most engines), a mouse wheel (up opens the backlog in many engines, Unverified per engine), and a keyboard now and then (Ctrl to skip, name entry).

**VoidLink** ([source, `Integration` branch](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/tree/Integration/VoidLink/Input)). The touch modes are `Native`, `NativeOnly`, `Relative`, `Absolute` and `Disabled` ([StreamView.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/StreamView.m)). For VNs use **Absolute**. From [AbsoluteTouchHandler.m](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/AbsoluteTouchHandler.m):
- **Tap:** the cursor jumps to the finger and left-clicks. Taps within a small deadzone of the last one don't move the cursor, which "makes double-clicking easier". An optional delayed left-click setting exists.
- **Hold still for 0.65 s** (`LONG_PRESS_ACTIVATION_DELAY`): right-click.
- **One-finger drag:** a left-button drag.
- **Two fingers:** these cancel the click. With gesture passthrough on, they go to the gesture handler, which sends **two-finger drag as mouse wheel**, with optional horizontal scroll, inertia, and a scroll-sensitivity setting ([RelativeTouchGestureHandler.swift](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Input/RelativeTouchGestureHandler.swift)). The setting's label in the app is Unverified.
- **Keyboard:** a multi-finger tap, with the finger count set by `keyboardToggleFingers`.
- **Edges:** touches that start near the left or right edge in the top 40% of the screen aren't sent to the PC. They're presumably kept for VoidLink's own UI (Unverified).
- **Native** mode passes real touch points to Windows. Sunshine accepts them with `native_pen_touch`, on by default ([configuration](https://github.com/SunshineStream/Sunshine/blob/master/docs/configuration.md)). Whether a VN engine sees a two-finger pan as a wheel is Unverified, so Absolute is the safer default.
- **Relative** mode is the trackpad fallback. Its "zoom viewport" option pinch-zooms the stream locally, which helps with small text.

**Upstream Moonlight iOS** ([master](https://github.com/moonlight-stream/moonlight-ios/tree/master/Limelight/Input)). The Touch Mode setting picks Touchpad or Absolute.
- **Absolute** ([AbsoluteTouchHandler.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/AbsoluteTouchHandler.m)): a tap left-clicks at the finger, a 0.65 s hold is a right-click, and a drag is a left drag. **Any second finger is ignored, so there's no scroll.**
- **Touchpad** ([RelativeTouchHandler.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/RelativeTouchHandler.m)): a tap is a left-click, a two-finger tap a right-click, a two-finger vertical drag scrolls, and a 0.65 s hold then drag is a left drag.
- **Both modes:** a three-finger tap toggles the keyboard, whose toolbar has Windows, Esc, Tab, Shift, Ctrl, Alt and Delete ([StreamView.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/StreamView.m)).

**RustDesk** ([gesture help](https://github.com/rustdesk/rustdesk/blob/master/flutter/lib/mobile/widgets/gesture_help.dart)). The mode is switched from the bottom toolbar ([mobile manual](https://rustdesk.com/docs/en/manual/mobile/)).
- **Touch mode:** one-finger tap = left mouse, long tap = right mouse, one-finger move = mouse drag, three fingers vertically = mouse wheel, two-finger move = move the canvas, pinch = zoom the canvas.
- **Mouse mode:** the same, except double-tap and move is a drag, and a two-finger tap is also a right-click.

**Windows App (RDP)** ([Microsoft Learn](https://learn.microsoft.com/en-us/windows-app/input-keyboard-mouse-touch-pen), iOS tab).
- **Direct touch:** tap = left-click, tap and hold = right-click, native Windows touch and multi-touch. No wheel gesture is listed.
- **Mouse pointer:** two-finger hold then drag = mouse wheel. Pinch zoom stays local.

## Tailnet behaviour

- **Direct.** Every candidate except the Out row connects straight to the laptop's tailnet IP. Sunshine treats `100.64.0.0/10` as LAN ([network.cpp](https://github.com/SunshineStream/Sunshine/blob/master/src/network.cpp)), so the default `origin_web_ui_allowed = lan` admits tailnet devices, and the home LAN too. That's why the Windows Firewall rules are scoped (setup step 3).
- **MTU.** Tailscale's MTU is 1280. Moonlight's client library treats 100.x as *remote*, because CGNAT space isn't counted as private for this check. It then caps IPv4 packets at 1024 bytes "to avoid fragmentation", and IPv6 at 1184 ([Connection.c](https://github.com/moonlight-stream/moonlight-common-c/blob/master/src/Connection.c), [PlatformSockets.c](https://github.com/moonlight-stream/moonlight-common-c/blob/master/src/PlatformSockets.c)). With WireGuard's overhead, that fits under 1280 with nothing to tune. Sunshine's troubleshooting page calls a lower MTU a "last resort" ([troubleshooting](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2troubleshooting.html)).
- **At home:** the phone and the laptop should get a direct Tailscale path over the LAN. The WireGuard layer costs a little phone CPU (Unverified how much).
- **Away, through DERP.** Mobile networks are often behind CGNAT, so the path may fall back to DERP. (Home isn't: verified 2026-12-22, follow-up 34; this note first assumed it was.) DERP "blindly forwards already-encrypted traffic" ([DERP](https://tailscale.com/kb/1232/derp-servers)).
  - Moonlight's UDP video over DERP is a known weak spot. Expect it to work at a lower bitrate, with stutters (accepted, Brief Q18; Unverified).
  - RustDesk and RDP run over TCP, which a relay handles more gracefully.
  - A **Tailscale Peer Relay** on a public node would replace DERP for this traffic ([Peer Relays](https://tailscale.com/kb/1591/peer-relays)). It's not planned (Q18): homelab was thought to be behind the same CGNAT. The CGNAT part no longer holds (2026-12-22, follow-up 34); if streaming away stutters, homelab as a peer relay is worth a look.

## Launching Ludusavi-wrapped VNs

- **Desktop entry (start here).** Sunshine's default app list has "Desktop" ([app examples](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2app__examples.html)). Connect, then double-tap the VN's wrapped shortcut on alice's desktop, which is now on the virtual display. In VoidLink's Absolute mode, a double-tap is a double-click at the finger. Ludusavi's `--gui` dialogs (`--ask-downgrade`) show on the stream like any window.
- **One app entry per VN (optional).**
  - **Command:** the shortcut's full target, `"C:\Tools\ludusavi\ludusavi.exe" wrap --force --ask-downgrade --gui --name "<title>" -- "C:\Games\<Title>\<game>.exe"`.
  - **Working Directory:** the game folder. Sunshine defaults to the target's own folder, which here would be Ludusavi's.
  - **Elevated:** off ([incident](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)).
  - **Ending:** `ludusavi.exe` lives until the game exits and the backup is done, so ending the game should end the stream after the backup (Unverified).
  - **Prep commands:** per-app prep commands add to the global VDD one.
- **Locale.** Streaming changes nothing in the session. The game runs in alice's console session with the system locale `ja-JP`.
- **Japanese text input.** Moonlight sends typed text as UTF-8 (`LiSendUtf8TextEvent`, [StreamView.m](https://github.com/moonlight-stream/moonlight-ios/blob/master/Limelight/Input/StreamView.m)), so the iPhone's Japanese keyboard should type straight into a name-entry box (Unverified per engine).

## Starting the laptop remotely

None of this is in the trial (Brief Q17). Booting into Windows and signing in to alice by hand is the baseline.

- **The tailnet first.** The Surface's Tailscale is unattended, so it's reachable as soon as Windows is up. The Omen's isn't until follow-up 74, so a phone away from home can't reach it before someone signs in ([unattended](https://tailscale.com/kb/1088/run-unattended)).
- **Wake-on-LAN.** Moonlight-based clients have a WoL button.
  - **What Windows supports:** WoL from sleep (S3) and hibernate (S4), not from shutdown (S5) or fast startup. Modern Standby wakes on a magic packet natively ([power states](https://learn.microsoft.com/en-us/windows/win32/power/system-power-states)).
  - **The Surface, as it is, can't be woken (2026-12-21).** Microsoft's Surface page: *"Surface devices must be plugged into AC power and use a Surface Ethernet adapter or docking device that is connected to a wired network."* Wi-Fi isn't among the ways it lists, and the Surface is Wi-Fi only, with no Ethernet port.
    - **With a Surface Ethernet adapter or dock, on AC power,** it wakes from Modern Standby with no settings to change ([WOL for Surface](https://learn.microsoft.com/en-us/surface/wake-on-lan-for-surface-devices)).
    - **From hibernate (S4) or shutdown (S5)** it wakes only through a Surface Dock 2, whose supported list names the Surface Laptop 5 ([WOL with Surface Dock 2](https://learn.microsoft.com/en-us/surface/wake-on-lan-surface-dock2)). Whether the Thunderbolt 4 Dock does too is unclear from these pages.
    - **Booted into Linux (`laptop-1`),** none of this applies.
  - **The Omen over Wi-Fi:** wake depends on the laptop and its driver (Unverified).
  - **VoidLink's wake action (source read 2026-12-21, [`WakeOnLanManager.m`](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/Network/WakeOnLanManager.m), [`MainFrameViewController.m`](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/blob/Integration/VoidLink/ViewControllers/MainFrameViewController.m)):**
    - **Where the MAC comes from:** it uses the host's stored MAC, which is filled in from Sunshine's server info at pairing. That's where it most likely comes from; `ServerInfoResponse.m` wasn't read. There's no field to type one in, as far as the code read shows (the host-settings screen wasn't read).
    - **An unknown MAC:** if it's empty or `00:00:00:00:00:00`, VoidLink shows "Host MAC unknown, unable to send WOL Packet" and sends nothing.
    - **Where the packet goes:** to the host's local, external, current and IPv6 addresses, `255.255.255.255`, and the broadcast address of the phone's Wi-Fi network (`en0`'s netmask, or `/24` if it can't read one). It goes to port 9, port 47009, and Sunshine's ports 47998, 47999, 48000, 48002 and 48010, shifted from the host's base port.
    - **The menu label** is probably "Wake PC", shown on a long-press only while the PC is offline. It's from a summary of the file, not the code itself (Unverified).
  - **Sunshine reports no MAC over the tailnet.** The PC was added in VoidLink as `192.0.2.12`, and Sunshine logs `Unable to find MAC address for 192.0.2.12`, because the Tailscale adapter has none (log noise on the [Sunshine](../services/sunshine.md) page). Once a wired adapter is in use, the phone would have to reach Sunshine once by that adapter's LAN address, so that Sunshine reports the adapter's MAC (Unverified). Whether VoidLink keeps the MAC once the PC is switched back to its tailnet address is also Unverified.
  - **Away from home:** a magic packet is a LAN broadcast and doesn't cross the tailnet, so something on the home LAN would have to send it. homelab is always on, so the phone could SSH to it over the tailnet and send the packet from there, for example with `wakeonlan <MAC>`. That needs the wired adapter too, and it's untried.
- **Default boot entry.** Each laptop dual-boots. A cold boot goes to the default entry, so make Windows the default, or use GRUB's "saved" default (Unverified on both).
- **Auto sign-in to alice** (Sysinternals Autologon or `AutoAdminLogon`). Not recommended for a laptop that travels: it signs in for anyone holding it and stores the password on the machine.
- **Signing in through the stream.** Whether Sunshine streams the lock screen is Unverified. Vibepollo says the login screen and UAC prompts "are still captured" ([README](https://github.com/Nonary/vibepollo)).

## Setup outline: recommended, on the Surface (Sunshine + VDD + VoidLink)

Steps only. The paste blocks come when this is set up.

1. **Check the Surface** (read-only): that no other streamer or virtual display driver is installed, and that Tailscale is up. The hardware is already known (Q16).
2. **Install Sunshine** v2026.914.233613 or newer stable, from the MSI on the [releases page](https://github.com/SunshineStream/Sunshine/releases). It runs as a service. Open `https://localhost:47990` on the Surface and create the web UI login. Write `<SUNSHINE_WEB_UI_PASSWORD>` in the Playbook ([ADR 0001](../adr/0001-no-secrets-in-the-playbook.md)), with the real value in the password manager.
3. **Tailnet-only:**
   - `origin_web_ui_allowed = pc`.
   - `upnp` disabled (the default).
   - Scope the Windows Firewall inbound rules for Sunshine's ports (base port 47989 and its offsets) to remote addresses `100.64.0.0/10`. Which rules the MSI creates is Unverified.
4. **Encoder:** `encoder` auto (QuickSync is the only GPU), `hevc_mode` auto, `native_pen_touch` on. In the log, check that the HEVC probe reports 4:4:4. The exact log wording is Unverified.
5. **Install the VDD** 25.7.23 with `winget install --id=VirtualDrivers.Virtual-Display-Driver -e`.
   - In `C:\VirtualDisplayDriver\vdd_settings.xml`, keep 1920×1080 at 60 Hz, plus 1280×720 for VNs that change mode.
   - Read its device instance ID with `pnputil /enum-devices /class Display`, and its `device_id` from Sunshine's log.
   - Back up the XML first. Undo is `winget uninstall` (README: uninstall before major GPU driver updates).
6. **Sunshine display settings:**
   - `output_name = <VDD_DEVICE_ID>`.
   - `dd_configuration_option = ensure_only_display`.
   - `dd_resolution_option = auto`.
   - `global_prep_cmd = [{"do":"pnputil /enable-device \"<VDD_INSTANCE_ID>\"","undo":"pnputil /disable-device \"<VDD_INSTANCE_ID>\"","elevated":true}]`.
   - Then disable the VDD once, so it's off outside streams.
   - If the order of prep command and display change doesn't work (Unverified), leave the VDD enabled and drop the prep command.
7. **On the iPhone,** buy VoidLink - Extreme ($1.99). Add the PC `192.0.2.12`, and enter the PIN it shows in the web UI's PIN page.
8. **VoidLink settings:**
   - **Touch:** mode Absolute, with two-finger gesture passthrough on and the keyboard on a three-finger tap.
   - **Video:** codec HEVC, YUV 4:4:4 on (try the SDR Performance Workaround as its tip suggests), resolution 1920×1080 (custom), "Optimize game settings" on, 60 fps (or 30 to save battery).
   - **Bitrate:** 20-40 Mbps at home, 5-10 away. Frame interpolation off.
9. **First stream:**
   - Sign in to alice and connect to "Desktop". The panel should go dark and the phone show a 1920×1080 desktop.
   - Set the virtual display's scale to 100% in Settings → System → Display.
   - Check the stats overlay for "HEVC YUV444".
   - Double-tap a wrapped shortcut and run the VN full screen.
10. **Record it:** `docs/services/sunshine.md`, with the Surface on the `Host:` line, `tailnet-only` Exposure, and the VoidLink setup under "How it's set up" (Brief Q19). It's written at install time.

**Fallback if the VDD route fails:** uninstall Sunshine and the VDD, and install Vibepollo 2.18.9 stable (`VibepolloSetup.exe`) instead. Use `virtual_display_mode = per_client`, `dd_activate_virtual_display = true` and `dd_virtual_display_scale = 100`. Steps 3, 7 and 8 are unchanged. Accept the security gap noted above, on a tailnet-only laptop with one paired phone.

## The Omen

What differs from the Surface:
- **Same Sunshine,** same config except the display settings. One setup on both laptops, paired separately: add `192.0.2.11` as a second PC in VoidLink.
- **Unknowns first** (Q15, a read-only block on the Omen): GPU(s), graphics mode (Hybrid/Optimus or discrete; the setting's name in OMEN Gaming Hub is Unverified), panel resolution and scaling, Windows edition, system locale.
- **Encoder and 4:4:4.** Sunshine captures "only from the GPU driving the display" ([getting started](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2getting__started.html)). On a hybrid laptop that's often the iGPU. NVIDIA and Intel encoders can do 4:4:4, and AMD can't ([PR #2533](https://github.com/LizardByte/Sunshine/pull/2533)). The VDD can pick its render adapter, automatically or by hand, since 24.8.6 ([releases](https://github.com/VirtualDrivers/Virtual-Display-Driver/releases)), which could put an Optimus laptop's stream on the dGPU (Unverified).
- **Virtual display optional.** If the Omen's panel is 16:9 at a modest scale (likely 1920×1080, Unverified), mirroring it is fine, with no VDD and no prep command. Add the VDD only for lid-closed use or a scaling problem.
- **Tailscale:** do follow-up 74 before any away-from-home test (Q17). The dev account is `guest`, and the same console-session rule applies.

## Setup outline: runner-up (RustDesk direct IP)

1. Install RustDesk 1.5.3 (2026-11-09) on the laptop's Windows as a service ([releases](https://github.com/rustdesk/rustdesk/releases)).
2. In Settings → Security, turn on "Enable direct IP access" (port 21118). Set a permanent password, `<RUSTDESK_PASSWORD>` in the Playbook. Scope the firewall rule for TCP 21118 to `100.64.0.0/10`. The client setting is `direct-server`, with `direct-access-port` defaulting to 21118 ([advanced settings](https://rustdesk.com/docs/en/self-host/client-configuration/advanced-settings/)).
3. On the iPhone, install RustDesk (free; 1.5.3; the listing declares coarse location, device ID and usage data for analytics, not linked to you, [App Store](https://apps.apple.com/us/app/-/id1581225015), 2026-11-28). Type `192.0.2.12` (or the Omen's `192.0.2.11`) in the ID field. Whether the iOS app still contacts RustDesk's public server when connecting by IP is Unverified.
4. Switch to Touch mode. In Display settings, turn on "True color (4:4:4)" and set quality to best. RustDesk mirrors the panel. With the Surface's 200% scaling, the VN window is small unless the VDD is also used (Unverified with RustDesk).
5. Launch VNs from the desktop shortcuts, as with the recommended setup.

## Other candidates

- **Windows RDP.** A PC can host only on Pro, Enterprise, Education or Server editions ([Enable Remote Desktop](https://learn.microsoft.com/en-us/windows-server/remote/remote-desktop-services/remotepc/remote-desktop-allow-access)). The Surface has Pro, and the Omen's edition is unknown. Windows App on iOS is free ([App Store](https://apps.apple.com/in/app/windows-app-mobile/id714464092)). Connecting locks the console (Unverified on 26H2). Direct3D 9 VNs inside an RDP session are Unverified. It can't share a session with Sunshine.
- **VoidLink (non-Extreme)** is the same app, listed as a utility for mainland China, South Korea and Vietnam ([README](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm)). Use Extreme.
- **LuminalShine,** another Sunshine fork met in round 1, wasn't researched.
- **Steam Link** (free, 1.4.5) needs "a computer running Steam" ([App Store](https://apps.apple.com/us/app/steam-link/id1246969117)), so a Steam account. Fails the dealbreaker.
- **Parsec** uses its own STUN server, and its relay is an enterprise product ([connectivity](https://support.parsec.app/hc/en-us/articles/32381460716180-Parsec-Connectivity-Requirements)). **Chrome Remote Desktop** needs a Google account and STUN ([help](https://support.google.com/chrome/answer/1649523)). Contrast only.
- **VNC** wasn't researched. It has no hardware video codec path.

## Open questions: what the trial must check

Before installing:
- Check the September advisory's CVE ID against [Sunshine's advisories](https://github.com/SunshineStream/Sunshine/security/advisories). It's cited here as CVE-2026-111044, an unusually long number. Rely on the GHSA ID instead.

On the Surface:
- Does Sunshine apply `ensure_only_display` to the VDD when a prep command enables it at stream start, and does the panel come back after the stream? If not, does leaving the VDD always enabled work?
- Does the VDD 25.7.23 install and run on 26H2 build 26300 without a trust prompt?
- Does the HEVC probe pass for 4:4:4 on Iris Xe, and does VoidLink's overlay show "HEVC YUV444"? Is decoding smooth on the iPhone, so the A19 Pro decodes RExt in hardware? Try 8-bit, then the SDR Performance Workaround (10-bit).
- Does the virtual display come up at 100% or need setting once, and is the setting kept between streams and per user?
- LeyLine on the virtual display: does it start, fill the screen in full screen, and need nothing beyond the existing `HIGHDPIAWARE`? Same for one Ren'Py and one KiriKiri VN.
- Fast user switching: does the stream follow the console, and does switching back to alice restore it?
- The Surface's heat, fan and battery over 30 minutes at 60 fps, plugged in and not.

On the phone and the network:
- VoidLink: the label of the two-finger scroll passthrough setting. Does scroll open the backlog in LeyLine, a Ren'Py VN and a KiriKiri VN, and does a 0.65 s hold work as a right-click, or does Native mode work better?
- Ludusavi app entries: does the stream end only after the backup, and do `--ask-downgrade --gui` dialogs show?
- Away from home on mobile data: direct or DERP (`tailscale status`), and does the UDP stream hold up over DERP at 5-10 Mbps?
- Phone battery over 30 minutes at 60 fps versus 30 fps.

On the Omen:
- Its GPU, graphics mode, panel, edition and locale. Does Sunshine pick the GPU driving the panel, and does 4:4:4 negotiate there?

Only if the fallbacks are tried:
- Vibepollo: does 2.18.9 install cleanly, and has a later stable merged Sunshine's September 2026 fixes (look for `X509_cmp` in `src/crypto.cpp`)?
- RustDesk: sharpness with True color on iOS, and whether connecting by IP stays off RustDesk's servers.

## Trial result (2026-11-28)

Follow-up 84 installed the recommended setup on the Surface. The setup as it stands is on the [Sunshine](../services/sunshine.md) page. Against the open questions above:

- **The September advisory's CVE ID:** GHSA-6jvv-jqr7-m6m3 does show CVE-2026-111044 (High, 7.6), affecting ≥ 2026.329.165800 and patched in v2026.906.222525. No advisory after v2026.914.233613 affects it. The newest, GHSA-fp6g-27w5-489j (2026-09-15), covers Linux only and is fixed in that release.
- **The prep command vs the display change:** the display change comes first. With the VDD disabled, `ensure_only_display` failed (`DevicePrepFailed`), the stream mirrored the panel, and at the end the revert ran after the undo had removed the device ([incident](../incidents/2026-11-28-sunshine-prep-command-after-display-switch.md)). The fallback works: the VDD stays enabled, and "PC screen only" keeps it inactive between streams. The panel went dark at stream start and came back after Quit App, with a clean revert.
- **The VDD 25.7.23 on 26H2 build 26300:** it installs and runs, but **with a trust prompt** for the SignPath-signed driver. winget installs only the VDD Control app. The app installs the driver, and it fails to find `devcon.exe` if started through winget's alias.
- **4:4:4: it works end to end** (verified 2026-11-29, follow-up 85 (a)).
  - **The iPhone 17 Pro Max decodes HEVC 4:4:4:** VoidLink's overlay at its **Detailed** level shows `HEVC YUV444`. The plainer level shows no codec line, which is why the first trial saw none.
  - **The Iris Xe encodes it:** at `min_log_level = debug`, Sunshine logged the request `chromaSamplingType:1`, the HEVC probe's `YUV444: supported` (H.264: unsupported), and the session at `profile: hevc rext`, 8-bit. The probe passes on the panel at startup and again on the VDD at stream start. The Tiger Lake doubt from PR #2533 doesn't apply here.
  - **Info-level logs** record the colour space, bit depth and range of each session, never the chroma.
  - **AV1:** its probe fails on Iris Xe, as predicted.
- **The scale on the virtual display:** 100% (96 DPI) during a stream, measured 2026-11-29 (follow-up 85 (i)). It's the VDD's recommended scale, so nothing has to be kept. The first stream's setting went through Custom scaling and put the panel at 100% too ([incident](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md)).
- **A VN on the virtual display:** Hentai Prison ran and played correctly. On 2026-11-29 (follow-up 85 (b), user):
  - 9-nine- Episode 1 (KiriKiri): reading and choices work.
  - LeyLine: reading, saving, the backlog and full screen work.
  - A long press works as right-click, and a two-finger drag opens the backlog.
  - Ludusavi's wrap backed up on each quit.
  - Ren'Py: not tried, because none is installed.
  - **Start order:** 9-nine, running full screen before the stream started, crashed at the display switch. Started inside the stream, it ran normally ([incident](../incidents/2026-11-29-9-nine-crashed-when-a-stream-started.md)).
- **Away from home** (follow-up 85 (d)): on mobile data the path was `direct`, not DERP, with a 39 ms ping. At 10 Mbps it's readable, but transitions lag, the audio stutters and CG fades drop frames. Not pursued, since streaming is mostly at home.
- **Fast user switching** (follow-up 85 (f)): Sunshine streams whichever account holds the console, the lock screen included. Signing in or out drops the stream for a minute or two.
- **VoidLink touch:** there's no mode called Absolute. The modes are Touchpad, Native (needs Foundation Sunshine), Native Touch and **Single Point**, which is the absolute handler. A two-finger drag scrolls only with **gesture passthrough** on. A tap clicks under the finger.

- **Heat and battery** (follow-up 85 (e)): about 5 W for the CPU package and about 9 W for the whole system on battery, 41–43 °C with no throttling. That's about 22% of the battery an hour, so about 4½ hours from full.
- **Ludusavi app entries** (follow-up 85 (h)): one Sunshine entry per wrapped VN, kept in step by `tools/sunshine-sync-apps.ps1` from `addgame`. The stream ends only after Ludusavi's backup. Whether a `--gui` dialog shows on the phone wasn't tested, because none was needed.

- **A reboot** (follow-up 85 (c)): Sunshine starts by itself, "PC screen only" holds, and the VDD switches in. A VN entry started at the sign-in screen once ran invisibly, so the rule is to sign in first ([incident](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md)).

The trial is finished (follow-up 85, 2026-11-29). The Omen is follow-up 86.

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

Round 3 (2026-11-28, after the Surface findings):

21. **Host on the Surface?** Upstream Sunshine + the Virtual Display Driver, switched on only during a stream. Vibepollo only if that route turns out fiddly.
22. **Virtual display resolution?** 1920×1080 at 100% scaling, letterboxed on the phone.
23. **What's left unverified?** These get checked in the trial, not by more research:
    - the VDD on 26H2,
    - the prep-command order,
    - 4:4:4 decoding on the iPhone,
    - the Surface's heat and battery,
    - LeyLine on the virtual display.
24. **Research finished?** Yes. The trial install on the Surface is follow-up 84, done on 2026-11-28 (§ Trial result). Its paste blocks were PowerShell, run in `alice`.
