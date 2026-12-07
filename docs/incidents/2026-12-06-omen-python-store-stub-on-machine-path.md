# Agents on the Omen reported that Python wasn't installed

- **Date:** 2026-12-06
- **Status:** resolved
- **Service:** none (Python on the Omen's Windows, `desktop-pc`, account `guest`)
- **Runbook:** none

## Symptom

Agents running on the Omen kept reporting that it had no Python. A bare `python` printed "Python was not found; run without arguments to install from the Microsoft Store, or disable this shortcut from Settings > Apps > Advanced app settings > App execution aliases." (exit 9009 in PowerShell, 49 in Git Bash). `python3` and `py` both printed `Python 3.14.3`.

## Cause

Python 3.14.3 was installed for `guest` through the Python install manager (`PythonSoftwareFoundation.PythonManager` 26.4.240.0), in `C:\Users\guest\AppData\Local\Python\`. `guest`'s own `python.exe` alias in its `WindowsApps` folder ran it correctly.

But the **machine** PATH contained `C:\Users\alice\AppData\Local\Microsoft\WindowsApps`, alice's per-user app-alias folder. Windows puts the machine PATH before the user PATH, so every account found alice's `python.exe` first. For alice, that alias is the Store's "install Python" stub. alice's folder has no `python3.exe` or `py.exe`, which is why only bare `python` failed. Which installer put alice's folder on the machine PATH is unknown.

## Fix

1. Checked, elevated, that alice's own user PATH already contains `C:\Users\alice\AppData\Local\Microsoft\WindowsApps`. So removing it from the machine PATH doesn't take alice's aliases away from alice.
2. Elevated: backed up the key with `reg export 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' "$HOME\machine-env.bak-20261206.reg"` (saved as `C:\Users\guest\machine-env.bak-20261206.reg`). Then removed that one entry from the machine `Path`, read unexpanded and written back as `ExpandString`. No `WindowsApps` entry is left on the machine PATH. Undo: `reg import` the backup, then sign out and back in.
3. A registry write doesn't notify running programs. A `WM_SETTINGCHANGE` "Environment" broadcast (`SendMessageTimeout` to `HWND_BROADCAST`) made Explorer reload its environment, and then VS Code was fully restarted. No sign-out was needed. An earlier attempt to "sign out" turned out to be a session switch: Explorer and the logon session still dated from 16:27, so VS Code had kept the old PATH.

Verified 2026-12-06, in PowerShell and Git Bash: `python --version` prints `Python 3.14.3`, and `sys.executable` is `C:\Users\guest\AppData\Local\Python\pythoncore-3.14-64\python.exe`. `winget` still works (v1.29.380) and now resolves from `guest`'s own `WindowsApps` folder.

## Pitfalls found on the way

- **A machine-PATH change made directly in the registry only reaches processes started after Explorer reloads.** Either broadcast `WM_SETTINGCHANGE` "Environment" or really sign out (Start → account → Sign out). Locking the screen or using Switch user to elevate as alice doesn't count.
- **`[Environment]::SetEnvironmentVariable('Path', …, 'Machine')` in Windows PowerShell 5.1 reads the PATH expanded.** Writing that back would replace `%SystemRoot%`-style entries with fixed paths. Read with `GetValue('Path', $null, 'DoNotExpandEnvironmentNames')` and write with `-Type ExpandString`.
