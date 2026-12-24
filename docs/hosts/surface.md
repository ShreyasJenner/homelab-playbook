# surface

```
Status:     live (a host since 2026-11-28, when Sunshine went on it; a homelab client before that)
Role:       streams VNs to the iPhone (Sunshine); a Syncthing peer for game saves; the main laptop
Hardware:   Microsoft Surface Laptop 5: Intel Core i7-1265U (12th gen, Alder Lake-U), Intel Iris Xe Graphics,
            13.5" panel at 2256x1504 (3:2), no Ethernet port
OS:         dual-boot: Windows 11 Pro 26H2, build 26300.9974 (laptop-3); Linux (laptop-1). Never both online.
Accounts:   Windows: alice (bob, VNs) and ShreyasJenner (dev, since 2026-11-26), both local
            Administrators; Linux: alice
Tailnet:    laptop-3 192.0.2.12 (Tailscale unattended, owned by alice); laptop-1 (Linux)
Verified:   2026-11-28 (Windows: build, GPU, Administrators group, display devices); 2026-11-29 (System Protection, C: size, display scales); 2026-11-30 (panel modes); 2026-12-07 (AcctBridge); 2026-12-12 (`C:\Tools\tsukiweb`, follow-up 119); 2026-12-13 (Syncthing's boot task, follow-up 105; Smart App Control); 2026-12-15 (`C:\Tools\ludusavi` scripts, follow-up 95); 2026-12-17 (`paste-out` in both profiles, follow-up 131); 2026-12-18 (`C:\Tools\tsukiweb` and `C:\Tools\antimicrox`, Tsukihime's kiosk mode); 2026-12-23 (`getsetup` in `C:\Tools\ludusavi`, C: 17.8 GB free)
```

## What it's for

The laptop that's used most (research Brief Q16). Its Windows side runs two homelab services: [Sunshine](../services/sunshine.md), which streams visual novels to the iPhone over the tailnet, and [ActivityWatch](../services/activitywatch.md), which counts how long each one is played (since 2026-11-30). It's also a peer in the game-save sync ([Syncthing](../services/syncthing.md)) and a client of Nextcloud and homelab. Unlike [homelab](homelab.md), it isn't always on: it's off, asleep, or booted into Linux much of the time, so nothing else may depend on it.

The HP Omen (`desktop-pc` / `laptop-2`) is the other laptop. It has no host page, because it runs no service yet. Sunshine on it is follow-up 86.

## Windows (`laptop-3`)

### Accounts

| Account | Who | Used for | Notes |
|---|---|---|---|
| `alice` | bob | VNs, Steam, Sunshine streams | Owns Tailscale (unattended) and the Syncthing boot task. Must hold the console to stream its VNs: Sunshine streams whichever account does, the lock screen included ([Sunshine § Accounts and sign-in](../services/sunshine.md#accounts-and-sign-in)). |
| `ShreyasJenner` | ShreyasJenner, full name "Shreyas Jenner" | dev work, RimWorld | Local, since 2026-11-26 (follow-up 72). Tailscale's CLI refuses it (`401 … server mode`), though its traffic goes over the tailnet. |
| `Administrator` | built-in | none | In the Administrators group (2026-11-28) |

Both user accounts are local Administrators and run unelevated under UAC. Each has its own key to homelab ([homelab § SSH](homelab.md#ssh)). Each also has its own Gitea key `~/.ssh/id_gitea`, used through the `gitea` alias, and its `homeserver-repo` clone pushes over SSH (2026-11-28, [Gitea § SSH and clone URLs](../services/gitea.md#ssh-and-clone-urls)). alice's key is on Gitea account bob, ShreyasJenner's on ShreyasJenner. A Claude session in one account can't run commands in the other, so for now the user signs in to that account and runs them by hand. A scheduled task that runs them for Claude, unelevated, is in [Research: running commands in a second Windows account](../research/second-windows-account-commands.md). It's set up with `tools/acctbridge-setup.ps1`, and a step runs with `tools/acctbridge-run.ps1`. It has worked on the Omen since 2026-12-06 (follow-up 103, `guest` → `alice`; [trial results](../research/second-windows-account-commands.md#trial-results-the-omen-2026-12-06)).

**AcctBridge on the Surface** (follow-up 104, verified 2026-12-07): `alice` runs steps as `ShreyasJenner`.
- **Task:** `\AcctBridge\as-ShreyasJenner`, S4U as `ShreyasJenner`, no trigger, 30-minute limit. Only `alice` (with read and execute) and the admins can start it; `alice` unelevated can't disable it.
- **Folder:** `C:\ProgramData\AcctBridge\as-ShreyasJenner\`. `in\` is writable by `alice`, `out\` by `ShreyasJenner`, and `runner.ps1` and `tmp\` only by Administrators and SYSTEM. `runner.ps1` is runner v3, SHA-256 with CRs stripped `BFF051B6A3E398E6D484E22BA6F01D7F4A495290C6BF8F52C8B8E65CC7C5D89B`.
- **Running a step**, from `alice`, unelevated, in-process from its clone: `& tools\acctbridge-run.ps1 -Target ShreyasJenner -Command '…'` (or `-File`). The step runs as `laptop-3\shreyasjenner` in session 0, Medium, Administrators deny-only, with its own TEMP and HKCU. `ssh` to Gitea works from it with `ShreyasJenner`'s key, and so does `ssh homelab`. Give a step's `ssh` `-n`: without it, `ssh -o BatchMode=yes homelab true` hung after the server closed the connection, for 19 minutes on 2026-12-23 ([incident](../incidents/2026-12-23-acctbridge-step-hung-on-ssh-without-n.md)). It has no window and no DPAPI, so no GCM.
- **Not during a Sunshine stream:** steps aren't run while streaming (user, 2026-12-07), so that was never tested.
- **Undo** (elevated): `Unregister-ScheduledTask -TaskPath '\AcctBridge\' -TaskName 'as-ShreyasJenner' -Confirm:$false; Remove-Item -LiteralPath 'C:\ProgramData\AcctBridge\as-ShreyasJenner' -Recurse -Force`.

One catch: an S4U task for an admin account runs with its full admin token, so only the runner keeps steps unelevated ([incident](../incidents/2026-12-06-acctbridge-s4u-task-ran-with-admin-token.md)). The runner itself holds that token, so it loads only the machine's modules and compiles in its admin-only `tmp\`. `done.txt` shows both on every run (`utility=…`, `temp=…`).

### Display

- **Panel:** "Surface Calibrated Panel", `LQ135P1JX51`, 2256×1504 at **175%** scaling (verified 2026-11-28). Windows recommends 150%. The 175% was chosen in the Scale dropdown, so it's saved for the panel alone (`PerMonitorSettings`, `DpiValue = 1`, one step above the recommended scale). Custom scaling must stay off, since it applies to every display ([incident](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md)). A DPI-unaware program sees a 1289×859 screen. `LeyLine.exe` has `~ HIGHDPIAWARE` under alice's `HKCU\…\AppCompatFlags\Layers` for that reason ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)).
  - **Modes:** the Iris Xe driver offers 24 modes, from 640×480 to 2256×1504, among them 800×600, 1024×768, 1280×720 and 1920×1080 (read 2026-11-30).
  - **Lower modes get lower scales.** A game that switches to 1280×720 for full screen finds the panel at 96 DPI (100%). A system-DPI-aware game keeps 168 and is shrunk into a corner unless it has `HIGHDPIAWARE`. Symphonic Rain's `SR_En.exe` has it, written by the Program Compatibility Assistant with no `~` ([incident](../incidents/2026-11-29-symphonic-rain-full-screen-in-a-corner.md)).
  - **When a VN's picture is wrong on the panel:** see the [runbook](../runbooks/vn-display-wrong-on-surface.md).
- **GPU:** Intel Iris Xe, driver 32.0.101.7085 (`iigd_dch.inf`, published as `oem50.inf`). Its QuickSync encodes H.264 and HEVC, not AV1.
- **Virtual Display Driver** (since 2026-11-28): device `ROOT\DISPLAY\0000`, always enabled. Windows is set to "PC screen only", so it's inactive except during a Sunshine stream ([Sunshine § Virtual Display Driver](../services/sunshine.md#virtual-display-driver)). During a stream it's `\\.\DISPLAY5`, 1920×1080 at 96 DPI (100%, its recommended scale), and the panel keeps its 175% through the stream and the next sign-in (verified 2026-11-29).
  - **Before a major GPU driver update:** the VDD's README says to uninstall it first, or risk black screens.
  - **If Windows is ever switched to Extend or Duplicate** (Win+P), the VDD becomes an invisible second monitor until "PC screen only" is chosen again.

### System settings

- **System locale `ja-JP`** (code page 932) since 2026-11-23, for Japanese-engine VNs whose bundled Locale Emulator doesn't inject on this build ([incident](../incidents/2026-11-23-leyline-black-screen-on-surface.md)). Every non-Unicode program uses code page 932. One side effect: PowerShell 5.1 reads UTF-8 files without a BOM as 932 and garbles their non-ASCII text.
- **System Protection is on for `C:`** (since 2026-11-29, follow-up 87; verified 2026-11-29). Shadow storage is capped at 5%, 4.99 GB. The first restore point is "fu87 first restore point". Before that, protection was off on every volume, though nothing had disabled it (no policy keys, `VSS` and `swprv` at their default `Manual`). So `Checkpoint-Computer` failed with "disabled or no enabled devices" on 2026-11-28, and the Virtual Display Driver went in without a restore point. Make one by hand before a driver change: `Checkpoint-Computer -Description '<what>' -RestorePointType MODIFY_SETTINGS` (elevated). Windows allows one every 24 h by default. To make one sooner, set `SystemRestorePointCreationFrequency = 0` (DWORD) under `HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore`, make the restore point, and delete the value again in the same elevated block (done for "fu128 before ViGEmBus", #7, on 2026-12-15; [incident](../incidents/2026-12-15-no-virtual-pad-while-controller-mouse-on.md#also-on-the-way)). The value is unset otherwise. Undo: `Disable-ComputerRestore -Drive 'C:\'`, then `vssadmin delete shadows /for=C: /all`.
- **Smart App Control is off** since 2026-12-13 (user). It had switched itself from Evaluation to On on 2026-11-30, and it blocked the unsigned exes of LeyLine and 9-nine. It has no per-app exception ([incident](../incidents/2026-12-13-smart-app-control-blocked-vns-on-surface.md)). Defender's real-time protection is on. If a game stops starting, check `(Get-MpComputerStatus).SmartAppControlState`.
- **The registry's `ProductName`** says "Windows 10 Pro", as it does on every Windows 11 install. Read `EditionID` and `CurrentBuild` instead.

### Network

- **Tailscale** is unattended and owned by `alice` (`"ForceDaemon": true`, 2026-11-22), so the tailnet is up as soon as Windows starts, whoever is signed in. Use its CLI from `alice` ([Tailscale](../services/tailscale.md)).
- **Windows Firewall:** besides the defaults, the two inbound `Sunshine` rules, scoped to the tailnet (`100.64.0.0/10`, `fd7a:115c:a1e0::/48`). The whole policy from before Sunshine was exported to `C:\Users\alice\fu84-firewall-before-20261128.wfw`, deleted on 2026-12-12.
- **Listening for the homelab:** Sunshine on 47984, 47989, 47990 and 48010 (TCP) and its UDP ports, reachable from the tailnet only. The web UI on 47990 answers only to the Surface itself. Syncthing's GUI is on `127.0.0.1:8384`, and its sync port 22000 dials out to homelab. ActivityWatch is on `127.0.0.1:5600`, the Surface only (verified 2026-11-30).
- **Wi-Fi only.** The LAN address isn't recorded.

### What runs on it

| What | How it starts | Page |
|---|---|---|
| Sunshine v2026.914.233613 | service `SunshineService` (SYSTEM, Automatic) | [Sunshine](../services/sunshine.md) |
| Syncthing v2.2.0 (SyncTrayzor 2.2.0's `syncthing.exe`) | task `\Syncthing (save sync)` at startup, as alice (S4U), through a launcher that drops the admin token (since 2026-12-13) | [Syncthing](../services/syncthing.md) |
| Ludusavi v0.31.0, `addgame` | on demand, from the games' wrapped shortcuts | [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops) |
| Nextcloud Desktop 35.0.3 | alice's sign-in, classic sync | [Nextcloud](../services/nextcloud.md) |
| Tailscale | service, unattended | [Tailscale](../services/tailscale.md) |
| ViGEmBus 1.22.0 (driver 1.21.442.0, since 2026-12-15) | service `ViGEmBus` (System start); Sunshine makes a virtual Xbox 360 pad on it during a stream | [Sunshine § Gamepad](../services/sunshine.md#vigembus) |
| AntiMicroX 3.6.2 (the Backbone's buttons as keys and mouse actions, since 2026-12-15) | alice's sign-in, `antimicrox.lnk` in its Startup folder, in the tray | [Sunshine § Gamepad](../services/sunshine.md#antimicrox) |
| VDD Control 25.7.23 | on demand (winget portable, under alice's `%LOCALAPPDATA%`) | [Sunshine § Virtual Display Driver](../services/sunshine.md#virtual-display-driver) |
| ActivityWatch v0.14.3 (VN play time) | alice's sign-in, `ActivityWatch.lnk` in its Startup folder | [ActivityWatch](../services/activitywatch.md) |
| Play-time totals script (since 2026-12-15) | task `\ActivityWatch totals`, as alice (Interactive, Limited): 10 min after sign-in and daily at 12:00 | [ActivityWatch § The totals file](../services/activitywatch.md#the-totals-file) |

### Folders

| Path | Holds |
|---|---|
| `C:\Games\<Title>` | every game, the same path as on the Omen. Authenticated Users have Modify. |
| `C:\GameSaves\ludusavi` | Ludusavi's backups, synced by Syncthing. Authenticated Users have Modify. |
| `C:\Tools\tsukiweb` | Tsukihime's session script, its two `.bak-20261212*` versions (kept as its undo), `tsukiweb-session.ps1.bak-20261218` and `Tsukihime.lnk.bak-20261218` (from before kiosk mode, [Sunshine § Tsukihime](../services/sunshine.md#tsukihime)) and `icon.ico`, used by `Desktop\Tsukihime.lnk` ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)). `start-tsukiweb.cmd` was deleted on 2026-12-12 (follow-up 119). |
| `C:\ProgramData\SyncthingBoot` | Syncthing's launcher, its backup `syncthing-launch.ps1.bak-20261215`, its `launch.log`, and `tmp\` for its own compile. Only Administrators and SYSTEM can write to it, so Syncthing gets its TEMP elsewhere ([incident](../incidents/2026-12-14-syncthing-launcher-temp-unwritable-dropped-connections.md)). |
| `%LOCALAPPDATA%\Syncthing` (alice's) | Syncthing's home: config, keys, `index-v2\` (its SQLite database), `syncthing.log`, and `tmp\`, its TEMP since 2026-12-15 |
| `C:\Tools\ludusavi` | `ludusavi.exe`, `addgame.cmd`, `ludusavi-setup-games.ps1`, `ludusavi-second-account.ps1`, `sunshine-sync-apps.ps1` (since 2026-11-29), `ludusavi-wait-game.ps1` (with a lock since 2026-12-13; the version before is `.bak-20261213`), `playtime.cmd` and `activitywatch-vn-time.ps1` (the games and their play time over both laptops, since 2026-12-15; [ActivityWatch](../services/activitywatch.md#playtime-the-games-and-their-time-both-laptops)). On 2026-12-15, `ludusavi-setup-games.ps1`, `ludusavi-remove-game.ps1`, `sunshine-sync-apps.ps1` and `ludusavi-wait-game.ps1` were recopied so the tools read wait-script shortcuts (follow-up 95). The versions before are `.bak-20261215`. `getsetup.cmd` and `getsetup.ps1` since 2026-12-23, with `Desktop\Get game setup.lnk` in both accounts ([Syncthing § getsetup](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup)) |
| `C:\Tools\antimicrox` | AntiMicroX's profiles: `vn-default.amgp` (with L3+R3 since 2026-12-18; the one before is `vn-default.amgp.bak-20261218`), `symphonic-rain.amgp` and the latter's `.bak-20261215*` earlier versions ([Sunshine § Gamepad](../services/sunshine.md#antimicrox)), and `tsukihime-native.amgp.bak-20261217`, a blank profile no longer used ([Sunshine § Tsukihime](../services/sunshine.md#tsukihime)) |
| `C:\Users\Public\ludusavi-handoff` | files passed from `alice` to `ShreyasJenner` |
| `C:\Program Files\Sunshine\config` | `sunshine.conf`, its backups, `sunshine.log` (rewritten at each start) |
| `C:\VirtualDisplayDriver` | `vdd_settings.xml` and its backup |
| `C:\Users\alice\Nextcloud` | Nextcloud's sync root |
| `C:\Users\alice\tsukiweb-firefox` | Tsukihime's own Firefox profile, which holds its saves ([Syncthing § On the laptops](../services/syncthing.md#on-the-laptops)). Its `user.js` turns controllers off, so the Backbone reaches the game only through AntiMicroX (since 2026-12-17, [Sunshine § Tsukihime](../services/sunshine.md#tsukihime)). `tsukiweb-session.log` beside it is the session script's log. |
| `%LOCALAPPDATA%\activitywatch\activitywatch` (alice's) | ActivityWatch's config (with the title filter and `.bak-20261214` backups), data (`aw-server`) and logs; not backed up |
| `C:\Users\alice\playtime` | the Syncthing folder `playtime`: `totals-laptop-3.csv`, ActivityWatch's per-day totals, no titles ([ActivityWatch § The totals file](../services/activitywatch.md#the-totals-file)) |
| `%LOCALAPPDATA%\PlayTotals` (alice's) | `Write-PlayTotals.ps1` (the totals script), its `.bak-*` versions, `play-totals.log`, and a CSV backup from 2026-12-15 |

**alice's home folder** (`C:\Users\alice`) was cleared on 2026-12-12 of what follow-ups and debugging had left there: block output, registry and firewall exports, manifest backups, retired shortcuts and copies of game saves. They went to the Recycle Bin. Ludusavi held backups of every save those copies had. The pages that named those files say they're deleted, and undo steps that used them were rewritten to work without them. Since then, `tsukiweb-firefox\` and `tsukiweb-session.log` are the only homelab files there, besides output that later follow-ups left. Follow-up 119 (2026-12-12) left `tsukiweb-leftovers-20261212\` (copies of what it deleted) and `fu119-*.txt`. Follow-up 105 (2026-12-13) left `syncthing-task.bak-20261213.xml` (the boot task's undo) and `fu105-*.txt`. Follow-up 93 (2026-12-14/15) left `aw-export-laptop-3-20261214.json` (the title filter's undo; it holds window titles, so it stays off synced folders) and `fu93-*.txt`. Follow-up 128 (2026-12-15) left `fu128-*.txt` and the ViGEmBus installer in `Downloads\fu128\`. `fu93-1.txt` also holds window titles ([incident](../incidents/2026-12-15-play-totals-task-failed-silently.md#also-on-the-way-a-pre-check-printed-window-titles)) and can be deleted.

**Block output lives in `~\paste-out\`** in both accounts since 2026-12-17 (follow-up 131). The loose `*.txt` were moved there: 64 in `alice`'s profile and 38 in `ShreyasJenner`'s (through AcctBridge). So the `fu*.txt`, `tsukipack-*.txt`, `removegame-*.txt` and `ludusavi-setup-*.txt` that pages name as `~\…` are in `~\paste-out\` now. Each profile's `paste-out\moved-from-home.txt` lists what moved. Undo: `Get-Content "$HOME\paste-out\moved-from-home.txt" | ForEach-Object { Move-Item -LiteralPath "$HOME\paste-out\$_" -Destination $HOME }`. What's still loose: in `alice`'s, `aw-export-laptop-3-20261214.json`, `syncthing-task.bak-20261213.xml`, `tsukihime-offline-1.1.3-20261212.zip` and `tsukiweb-session.log`; in `ShreyasJenner`'s, `user-path.bak-20261126.txt`, the two `RimWorld.lnk.bak-20261202*` and `ludusavi-wait-game.log`. `addgame` and `removegame` in `C:\Tools\ludusavi\` were recopied the same day (hashes match the repo; old copies `.bak-20261217`).

## Linux (`laptop-1`)

User `alice`. Its key `alice@laptop-1` logs in to homelab through the alias `homeserver` ([homelab § SSH](homelab.md#ssh)). Game saves and Sunshine are Windows-only. The Linux side is out of scope for both ([game-save research](../research/game-save-sync.md#the-surfaces-linux-side)).

Verified 2026-12-15:
- **Desktop:** KDE Plasma on Wayland. It reads `~/.config/environment.d/` (systemd's generator), so a variable set there reaches apps started from the desktop after a re-login.
- **Shells:** the login shell is bash (`~/.bash_profile`), but Konsole starts zsh (`~/.zshrc`). So paste blocks for it must run in both (`AGENTS.md` § Paste blocks; [incident](../incidents/2026-12-15-laptop-1-paste-block-read-p-in-zsh.md)).
- **Claude Code:** only the VS Code extension (`~/.vscode-oss/extensions/anthropic.claude-code-*`). There's no `claude` on PATH. It has the [Telegraph](../services/telegraph.md#clients) client.

## Gaps

Not recorded:
- RAM
- disk size and layout, except that Windows' `C:` is about 100 GB (69 GB used, 31 GB free on 2026-11-29)
- firmware version
- the LAN address
- the Linux distribution
- which boot entry is the default

## Runbooks

- [SSH to homelab fails](../runbooks/ssh-to-homelab-fails.md)
- [Restoring an older game save](../runbooks/restoring-an-older-game-save.md)
- [Ludusavi asks whether to restore or back up older data](../runbooks/ludusavi-downgrade-prompt.md)
- [A VN's picture is wrong on the Surface's panel](../runbooks/vn-display-wrong-on-surface.md)

## Incidents

- [2026-11-22: Ludusavi and RimWorld were set to run as administrator](../incidents/2026-11-22-ludusavi-and-rimworld-run-as-admin.md)
- [2026-11-22: Nextcloud desktop couldn't sync folder names containing "?"](../incidents/2026-11-22-nextcloud-desktop-question-mark-folder-names.md)
- [2026-11-22: Syncthing usage reporting was on](../incidents/2026-11-22-syncthing-usage-reporting-on.md)
- [2026-11-23: LeyLine hung at a black screen, then showed garbled text](../incidents/2026-11-23-leyline-black-screen-on-surface.md)
- [2026-11-26: the Surface's backup was checked before it had synced](../incidents/2026-11-26-surface-backup-checked-before-sync.md)
- [2026-11-28: Sunshine's prep command ran after the display switch](../incidents/2026-11-28-sunshine-prep-command-after-display-switch.md)
- [2026-11-28: the panel came up at 100% after a custom scaling was set for the virtual display](../incidents/2026-11-28-surface-panel-at-100-percent-after-custom-scaling.md)
- [2026-11-29: Sunshine's gamepad-driver prompt stayed after `controller = disabled`](../incidents/2026-11-29-sunshine-gamepad-prompt-after-controller-disabled.md)
- [2026-11-29: 9-nine crashed when a Sunshine stream started under it](../incidents/2026-11-29-9-nine-crashed-when-a-stream-started.md)
- [2026-11-29: 9-nine stayed invisible after its Sunshine entry was started at the sign-in screen](../incidents/2026-11-29-9-nine-invisible-after-start-at-sign-in-screen.md)
- [2026-11-29: Symphonic Rain's full screen filled only a corner of the panel](../incidents/2026-11-29-symphonic-rain-full-screen-in-a-corner.md)
- [2026-12-02: RimWorld's self-restart skipped the backup, and a restore overwrote a colony](../incidents/2026-12-02-rimworld-restart-skipped-backup-and-colony-overwritten.md)
- [2026-12-13: Smart App Control turned itself on and blocked LeyLine and 9-nine](../incidents/2026-12-13-smart-app-control-blocked-vns-on-surface.md)
- [2026-12-15: no virtual pad while VoidLink's Controller Mouse was on](../incidents/2026-12-15-no-virtual-pad-while-controller-mouse-on.md)
- [2026-12-15: a paste block on `laptop-1` used bash's `read -p`, but Konsole runs zsh](../incidents/2026-12-15-laptop-1-paste-block-read-p-in-zsh.md)
- [2026-12-23: an AcctBridge step hung for 19 minutes on `ssh` without `-n`](../incidents/2026-12-23-acctbridge-step-hung-on-ssh-without-n.md) (resolved)
