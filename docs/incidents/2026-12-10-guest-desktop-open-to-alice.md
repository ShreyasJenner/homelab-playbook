# After follow-up 111, alice could still read and change guest's Desktop

- **Date:** 2026-12-10
- **Status:** resolved
- **Service:** none (Windows file permissions on the Omen, `desktop-pc`: `C:\Users\guest`, ShreyasJenner's dev account)
- **Runbook:** none (first occurrence)

## Symptom

Follow-up 111 removed `alice:(OI)(CI)(F)` from `C:\Users\guest`, plus `alice`'s own entries on two Silksong save files. A re-save of every ACL in the profile found 0 paths with `alice`'s SID. But the check, run as `alice` unelevated, could still list `C:\Users\guest\Desktop`, while the profile root and `.ssh` were "Access is denied" (`C:\Users\alice\fu111-3-check.txt`). guest's clone of this repo is on that Desktop.

## Cause

Two things that an SID count can't see:

- **Grants to groups.** `Desktop` had its own `BUILTIN\Users:(OI)(CI)(M)`, not inherited, and `alice` is in Users. Windows lets any account reach a folder it has rights to by its full path, even when the parent denies it (traverse checking is bypassed for everyone). So every account on the Omen could read and change guest's Desktop and everything below it. Three Riot Games folders had the same entry (`AppData\Local\Riot Games`, its `Riot Client`, and the Start Menu's `Riot Games`), and `AppData\Local\Temp\Cheat Engine` gave Everyone Full Control. Who added the Desktop entry isn't known. Riot Client's installer gives its own folders Users Modify.
- **Ownership.** `alice` owned 50 objects: `AppData\LocalLow\Project_Moon` (Lobotomy Corporation's saves) and `AppData\LocalLow\Team Cherry`, from 2025-10-03 12:40 on, probably copied over from `alice`. `icacls /save` stores only the DACL, so the owner never showed up. An owner can always rewrite an object's ACL, so `alice` could have granted itself access to those again.

What was ruled out (`C:\Users\alice\fu111-5-desktop-probe.txt`, through `\AcctBridge\as-guest` for guest's side):

- **The listing was a false positive:** ruled out. `Get-ChildItem` and `[IO.Directory]::GetFileSystemEntries` both returned 12 entries as `alice`.
- **`Desktop` is a link to somewhere `alice` can read:** ruled out. Its attributes were `ReadOnly, Directory`, with no link type or target.
- **The three paths an elevated `icacls /save` couldn't read** (`.ssh\config`, NVIDIA App's `McpServer\server.json`, VS Code's `askpass` folder) **hold an `alice` entry:** ruled out. Each is owned by guest. The first two grant only guest, and the third inherits.

The scan also found entries that Windows and apps set for themselves, which were left alone: app-container folders under `Packages\*\AC` (Authenticated Users, Anonymous, Guests), WSL's VM SIDs on its `.vhdx` files, service SIDs on `CloudStore` and `GameDVR`, Users read on VS Code's install and `SFAP`, deny entries on Epic's overlay files, and Everyone read on the two `.ssh\*.pub` public keys.

## Fix

As `alice` elevated (`C:\Users\alice\fu111-6-fix.txt`):

- **Backups** are in `C:\Users\guest\acl-bak-20261210-fu111\`: `desktop.txt`, `riot-local.txt`, `riot-startmenu.txt` and `cheatengine.txt` from `icacls /save /t`, and `alice-owned.txt`, the 50 paths.
- **Changes:** `BUILTIN\Users` was removed from the four folders (`icacls <path> /remove:g *S-1-5-32-545`), and Everyone from Cheat Engine's temp folder (`/remove:g *S-1-1-0`). These were the user's choice, knowing Riot Client may add its entry back on an update and that Cheat Engine's injection might rely on it. guest was set as owner of the 50 objects (`/setowner guest`): 0 failures, and 0 owned by `alice` afterwards.
- **Check** (`C:\Users\alice\fu111-7-check.txt`, verified 2026-12-10):
  - As `alice` unelevated, all of these are "Access is denied": the profile, Desktop, the repo clone, `.ssh`, Riot Games, Cheat Engine's temp, the Lobotomy and Silksong save folders, and a Lobotomy save.
  - Through the bridge as guest, all of these work: the Desktop and the clone list, the Lobotomy save reads (367,150 bytes, owner guest), `git status` runs, and `ssh homelab` connects.
- **Undo** (elevated):
  - ACLs: `icacls <parent> /restore C:\Users\guest\acl-bak-20261210-fu111\<file>.txt /c`. The parent is `C:\Users\guest` for Desktop, `AppData\Local` for Riot, `…\Start Menu\Programs` for the Start Menu folder, and `AppData\Local\Temp` for Cheat Engine.
  - Owners: `Get-Content C:\Users\guest\acl-bak-20261210-fu111\alice-owned.txt | ForEach-Object { icacls $_ /setowner alice /q }`.

Follow-up 55 counted only `guest`'s SID in `alice`'s profile, so grants to groups and owners there weren't checked. That's follow-up 112, with the Surface's two profiles.

The `fu111-*.txt` outputs named here were deleted on 2026-12-10, once recorded.
