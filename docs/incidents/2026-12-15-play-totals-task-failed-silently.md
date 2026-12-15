# The play-time totals task's second run failed, and the task said it succeeded

- **Date:** 2026-12-15
- **Status:** resolved (2026-12-15)
- **Service:** [ActivityWatch](../services/activitywatch.md) (the totals script and its task, on [the Surface](../hosts/surface.md); set up in follow-up 93)
- **Runbook:** none (first time)

## Symptom

The task `\ActivityWatch totals` showed `LastTaskResult 0` after its first run at 00:16:33, but `%LOCALAPPDATA%\PlayTotals\play-totals.log` said:

```
2026-12-15 00:16:12  written: days 2026-11-30..2026-12-15 (16), rows new 101, kept 0, total 101
2026-12-15 00:16:33  FAILED: Exception calling "Replace" with "3" argument(s): "The path is not of a legal form."
```

The first line is the run by hand, which created `totals-laptop-3.csv`. The second is the task's run, 21 s later.

## Cause

- **The failure:** [`tools/activitywatch-play-totals.ps1`](../../tools/activitywatch-play-totals.ps1) swapped the new file in with `[IO.File]::Replace($tmp, $csv, $null)`. PowerShell passes `$null` to a .NET `string` parameter as an empty string, and `Replace` rejects `""` as a backup path. The first run only hit `Move`, because the file didn't exist yet, so the dry run and the first run passed. Every run after that would have failed. Reproduced in a scratch folder: `$null` gives "The path is not of a legal form", `[NullString]::Value` works.
- **Why the task said 0:** the task runs the script through `conhost.exe --headless`, so no console window flashes over a VN. `conhost` doesn't pass the child's exit code on: `& conhost.exe --headless cmd.exe /c exit 3` set no exit code, where plain `cmd.exe /c exit 3` set 3. So `LastTaskResult` is always 0.

## Fix

- `[IO.File]::Replace($tmp, $csv, [NullString]::Value)`. Installed with a backup (`Write-PlayTotals.ps1.bak-20261215-002205`, and the CSV as `totals-laptop-3.csv.bak-…` in the same folder). Two task runs at 00:22 then logged `written: days 2026-12-12..2026-12-15 (4), rows new 55, kept 46, total 101`, with no temp file left over, and `playtime` reached homelab (`~\fu93-12.txt`).
- `conhost` stays. The script's log is where failures show, and the service page says so. The check is `Get-Content "$env:LOCALAPPDATA\PlayTotals\play-totals.log" -Tail 5`.

## Also on the way: a pre-check printed window titles

The first pre-check of follow-up 93 (`~\fu93-1.txt`, before the title filter) meant to print only Firefox titles matching `tsuki|localhost|5173`. In Windows PowerShell 5.1, `Invoke-RestMethod` returns a JSON array as one object, so `@(…)` held a single item, and grouping by `$_.data.title` joined **every** title from the last 3 hours into one line. Those titles were in the output file and in the chat. The fix in later blocks: assign the result first, or pipe it through `ForEach-Object { $_ }`, before filtering. The same trap was behind [2026-11-30](2026-11-30-removegame-left-sunshine-app-and-misread-syncthing.md). `~\fu93-1.txt` on the Surface can be deleted.
