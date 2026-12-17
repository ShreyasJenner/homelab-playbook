# A paste block was run but left no output

## Symptom

A paste block was reported as run, but its `Tee-Object` (or `tee`) output file doesn't exist, and nothing it should have changed has changed. `Tee-Object` creates its file as the pipeline starts, so a missing file means the block never started.

## Check

On the laptop, in the account the block was for (not elevated, read-only):

```powershell
& {
  Get-ChildItem "$HOME\paste-out\<task>-*.txt", "$HOME\<task>-*.txt" -ErrorAction SilentlyContinue | Select-Object FullName, Length, LastWriteTime
  Get-ChildItem C:\ProgramData\AcctBridge\*\in\step.ps1, C:\ProgramData\AcctBridge\*\out\done.txt -ErrorAction SilentlyContinue | Select-Object FullName, LastWriteTime
}
```

Then look at what the console printed when the block was pasted: the first red line is enough.

## Likely causes

1. **The block didn't parse.** PowerShell parses the whole `& { … }` before running any of it, so one error runs nothing. The console shows `Missing closing ')'`, `The string is missing the terminator: '@.` or similar. It happens with strings nested inside `"$( … )"` ([2026-12-10](../incidents/2026-12-10-paste-block-parse-error-ran-nothing.md)), and with a here-string whose closing `'@` or `"@` doesn't start its line after pasting ([2026-12-10](../incidents/2026-12-10-pasted-block-with-here-string-ran-nothing.md), not confirmed).
2. **It ran in another account, or elevated as another account.** `$HOME` then points at that account's profile, and the file is there.
3. **It's still running.** A block that calls `acctbridge-run.ps1` waits for the step, which can take minutes. The file exists, but it's still growing.
4. **It's an older block.** Blocks written before 2026-12-17 write straight into `$HOME`, not `$HOME\paste-out`. The Check looks in both.

## Fix

- For 1: parse the block as text in Windows PowerShell 5.1 (`AGENTS.md` § Paste blocks), fix the line it names, and hand it over again. If it has a here-string, save it as a `.ps1` file and run it with `& '<path>'` instead of pasting it.
- For 2: run it again in the right account, or read the output from that account's profile.
- For 3: wait, then read the file.

## Related incidents

- [2026-12-10: a paste block for follow-up 55 didn't parse, so nothing ran](../incidents/2026-12-10-paste-block-parse-error-ran-nothing.md)
- [2026-12-10: a pasted block with a here-string ran nothing](../incidents/2026-12-10-pasted-block-with-here-string-ran-nothing.md)
