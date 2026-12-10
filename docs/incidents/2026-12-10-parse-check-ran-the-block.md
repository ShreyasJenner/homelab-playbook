# Parse-checking a paste block ran it on the Omen

- **Date:** 2026-12-10
- **Status:** resolved
- **Service:** none (a PowerShell 5.1 paste block for follow-up 111, on the Omen's Windows, `desktop-pc`)
- **Runbook:** none (first occurrence)

## Symptom

Before handing over follow-up 111's pre-check, Claude parse-checked it, as `AGENTS.md` § Paste blocks requires. The parse check printed `no parse errors`, then the block's own output: the ACL of `C:\Users\guest`, the scan, and the rest. The block had run as `alice`, unelevated, in Claude's session in VS Code, which runs on the Omen. It wrote `C:\Users\alice\fu111-1-precheck.txt`. The block was read-only, so nothing changed, and its output was used as the pre-check.

## Cause

Claude saved the block to a file, then ran `powershell.exe -Command '<parse script>' <path to the file>`. `-Command` joins every argument after it into one command line, so the path became a final statement and ran the file after the parse script. The parse script got no `$args` and failed to read anything; its `no parse errors` line came from an empty parse. `AGENTS.md` says to pass the text in a single-quoted here-string, which this skipped.

## Fix

The later blocks were parsed only as text, in Claude's PowerShell tool (Windows PowerShell 5.1): either in a single-quoted here-string, or read with `[IO.File]::ReadAllText('<path>')` inside the same process and handed to `[System.Management.Automation.Language.Parser]::ParseInput`. Blocks that hand a step to AcctBridge had their inner here-string parsed too. No path or block text goes after `powershell.exe -Command` as an argument.

The `fu111-*.txt` outputs named here were deleted on 2026-12-10, once recorded.
