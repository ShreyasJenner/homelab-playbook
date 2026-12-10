# A paste block for follow-up 55 didn't parse, so nothing ran

- **Date:** 2026-12-10
- **Status:** resolved
- **Service:** none (a PowerShell 5.1 paste block on the Omen's Windows, `desktop-pc`, run as `alice` elevated)
- **Runbook:** none (first occurrence)

## Symptom

Follow-up 55's change block (backup of the profile's ACLs, removal of `guest`'s grant on `C:\Users\alice`, a count of what was left) was reported as run. But neither its output, `C:\Users\alice\fu55-6-change.txt`, nor its backup, `profile-acl.bak-20261210.txt`, existed, and `icacls C:\Users\alice` still listed `guest:(OI)(CI)(F)`. Nothing had changed.

## Cause

Two lines put a double-quoted string inside a subexpression of another double-quoted string:

```powershell
"backup: $($b.Count / 2) paths, $(@($b | Select-String -SimpleMatch "$sid)").Count) with guest's SID"
```

PowerShell 5.1's parser read the `)` inside `"$sid)"` as the end of the subexpression and reported `Missing closing ')' in subexpression` (line 10, column 80, and line 19). A parse error stops the whole `& { … } | Tee-Object` before anything runs, so there was no backup, no change and no output file. That's the safe way for it to fail. The block had been written without being parsed.

## Fix

The counts went into variables first (`$pat = $sid + ')'`, `$nb = @($b | Select-String -SimpleMatch $pat).Count`), and the string only expanded `$nb`. Before the block was handed over again, its text was checked with `[System.Management.Automation.Language.Parser]::ParseInput(…)`, which only parses: `no parse errors`. The rerun did what it was meant to.

From then on, each block in that session was parse-checked the same way before it was handed over. To check a block, put its text in a single-quoted here-string and pass it to `ParseInput`. It prints errors with line and column, and runs nothing.
