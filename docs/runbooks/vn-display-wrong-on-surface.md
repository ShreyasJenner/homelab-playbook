# A VN's picture is wrong on the Surface's panel

## Symptom

On [the Surface](../hosts/surface.md)'s own panel (2256×1504 at 175%), a VN that works on the Omen shows one of these:
- **Full screen fills only a corner.** The panel drops to a lower resolution, the game sits in the top-left, and the desktop or taskbar shows around it.
- **A black screen** in a window that's too big for the screen, with the game "Responding" and using a core.
- **A window that's blurry,** or too big or too small.

Not covered here:
- **Garbled text,** such as every line starting with a "g": a Japanese engine needs code page 932. The system locale has been `ja-JP` since 2026-11-23 ([Surface § System settings](../hosts/surface.md#system-settings)).
- **A crash when a Sunshine stream starts or ends under a running VN:** the display switched under it ([Sunshine § Playing a VN](../services/sunshine.md#playing-a-vn)).

During a Sunshine stream, the VN draws on the virtual display at 1920×1080 and 100%, so scaling problems don't happen there.

## Check

On the Surface, in Windows PowerShell 5.1 as `alice`, not elevated, with the game closed. Set the exe path, which is the last argument in the game's wrapped Desktop shortcut:

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\Desktop\dev\gitea\homeserver-repo\docs\runbooks\vn-display-check.ps1" -Exe 'C:\Games\<Title>\<game>.exe'
} 2>&1 | Tee-Object "$HOME\paste-out\vn-display-check.txt"
```

[`vn-display-check.ps1`](vn-display-check.ps1) is read-only. It prints:
- the exe's manifest DPI setting
- its compat layers
- the Program Compatibility Assistant's DPI fixes
- the attached displays and the panel's modes

Then it waits. Start the game from its Desktop shortcut, reproduce the problem, and quit from inside the game. While the game runs, it logs the panel's mode and the game window's size, monitor DPI, window DPI and awareness each time they change.

How to read the log:
- **Window DPI above monitor DPI** while it's wrong: Windows is shrinking a system-aware game (cause 1).
- **`awareness 0`**, a window bigger than the screen at 96 DPI, or a black screen: a DPI-unaware game (cause 2).
- **More than one display attached:** cause 4.
- **The panel's mode in full screen isn't the one the game asks for,** or the game's mode isn't in the list: cause 5.

## Likely causes

1. **A system-DPI-aware game, then a full-screen mode change.** The manifest's `<dpiAware>true</dpiAware>` makes the game keep the DPI from sign-in, 168. Full screen switches the panel to a lower mode, and Windows uses a lower scale there (1280×720 gets 96 DPI). Windows then shrinks the window by 96/168, so a 1280×720 window shows as about 731×411 in the corner. The Omen's lower scale makes the mismatch small or none.
   - *How it was told apart:* with `HIGHDPIAWARE` in effect, the log showed `awareness 2` and the window filling `1280x720`. The manifest alone gives `awareness 1`.
   - **Symphonic Rain, 2026-11-29.**
2. **A DPI-unaware game whose window doesn't fit.** It sees the panel as 1289×859, Windows stretches it, and a 1280×720 window from a synced config can overflow and hang the renderer.
   - **LeyLine, 2026-11-23**, then at 200%.
3. **The Program Compatibility Assistant has already fixed it.**
   - **What PCA does:** after a DPI problem, it can write `HIGHDPIAWARE` (with no `~`) for the exe under `HKCU\…\AppCompatFlags\Layers`, and log event 17 `ResolverName: HIGHDPIAWARE`. For a wrapped game, that event names `ludusavi.exe`.
   - **What it looks like:** the problem happens once, then not on the next launch.
   - **What to check:** if the check shows that value, run the game again before changing anything.
4. **A second display is active.** If Windows was switched to Extend or Duplicate (Win+P), the virtual display is an invisible second monitor ([Surface § Display](../hosts/surface.md#display)).
5. **The panel lacks the game's mode.** The Iris Xe driver offers 24 modes, 640×480 to 2256×1504, including 800×600, 1024×768, 1280×720 and 1920×1080 (read 2026-11-30). A game asking for a mode outside the list gets a different one.

## Fix

- **Causes 1 and 2: give the exe `HIGHDPIAWARE`,** in alice's `HKCU`. Back up first. A value PCA already wrote (cause 3) does the same job, so leave it.
  ```powershell
  $null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
    reg export 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' "$HOME\AppCompatFlags-Layers.bak-$(Get-Date -Format yyyyMMdd).reg" /y
    $exe = 'C:\Games\<Title>\<game>.exe'
    Set-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' -Name $exe -Value '~ HIGHDPIAWARE'
    (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers').$exe
  } 2>&1 | Tee-Object "$HOME\paste-out\vn-display-fix.txt"
  ```
  - **Target state:** the last line prints `~ HIGHDPIAWARE`, and a rerun of the check logs `awareness 2` with window DPI equal to monitor DPI.
  - **Undo:** `Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' -Name '<exe path>'`, or `reg import` the backup.
  - **Equivalent by hand:** the exe's Properties → Compatibility → Change high DPI settings → Override high DPI scaling behavior, Scaling performed by **Application**.
- **Cause 4:** press Win+P and choose **PC screen only**.
- **Cause 5:** pick one of the panel's modes in the game's own settings or resolution tool, if it has one.

Don't change the panel's scale to fix one game. The 175% is per display and was chosen on purpose ([Surface § Display](../hosts/surface.md#display)).

## Related incidents

- [2026-11-23: LeyLine hung at a black screen on the Surface, then showed garbled text](../incidents/2026-11-23-leyline-black-screen-on-surface.md) (cause 2, and the locale)
- [2026-11-29: Symphonic Rain's full screen filled only a corner of the Surface's panel](../incidents/2026-11-29-symphonic-rain-full-screen-in-a-corner.md) (causes 1 and 3)
