# The Tsukihime installer could overwrite a shortcut backup, and a repacked "zip" was a tar

- **Date:** 2026-12-12
- **Status:** resolved (2026-12-12)
- **Service:** [Syncthing](../services/syncthing.md) (the Tsukihime offline package, follow-up 117)
- **Runbook:** none (one-off)

## Symptom

Two slips while building the package, both caught before the Omen used it:

1. **A backup could have been overwritten.** On the Surface at 17:44, `install.ps1` moved the old `Desktop\Tsukihime.lnk` to `~\ludusavi-retired-shortcuts-20261212\Tsukihime.lnk` with `-Force` (`tsukipack-6-install-surface.txt`). That path was meant to hold follow-up 91's undo: the original unwrapped shortcut, which ran `start-tsukiweb.cmd`. In fact another session's home-folder cleanup (commit `4d86a9c`) had moved that folder to the Recycle Bin at 17:15, so the installer made a new folder and nothing was lost. The original is still in the Recycle Bin (read 2026-12-12).
2. **The zip wasn't a zip.** After repacking with the fixed installer, the file was 226.0 MB against 137.6 MB, and it began with `74 73 75 6B` ("tsuk", a tar header), not `50 4B 03 04`. It had already replaced the copy on homelab (`tsukipack-7-repack.txt`).

## Cause

1. The installer's `Move-Item … -Force` and `Copy-Item … .bak-<date> -Force` didn't check for an earlier backup with the same dated name.
2. The repack wrote to `….zip.new` with `tar.exe -a`, which picks the format from the extension. `.new` isn't one it knows, so it wrote an uncompressed tar, which was then renamed to `.zip`. `tar -x` would still have extracted it, but Explorer's "Extract all" wouldn't.

## Fix

1. `install.ps1` now never overwrites a backup: if the dated name is taken, it adds the time (`Tsukihime-<HHmmss>.lnk`, `tsukiweb-session.ps1.bak-<date>-<HHmmss>`). The fixed installer went into the rebuilt package.
2. Repacks use `tar.exe --format zip` with a temporary name ending in `.zip`. Each one checks that the file starts with `50 4B 03 04`, that .NET's `ZipFile` opens it, and that its file count equals the staging folder's, before it replaces anything. The rebuilt zip passed all three, and homelab's hash matched (`tsukipack-7b-repack.txt`).
