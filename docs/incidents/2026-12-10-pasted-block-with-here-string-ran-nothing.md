# A pasted block with a here-string ran nothing

- **Date:** 2026-12-10
- **Status:** resolved (worked around; the cause wasn't confirmed)
- **Service:** none (a PowerShell 5.1 paste block for follow-up 111, on the Omen's Windows, `desktop-pc`, run as `alice` unelevated)
- **Runbook:** [A paste block was run but left no output](../runbooks/paste-block-ran-nothing.md)

## Symptom

Follow-up 111's fifth block, a read-only probe that hands a step to `\AcctBridge\as-guest`, was reported as run. But its output file, `C:\Users\alice\fu111-5-desktop-probe.txt`, didn't exist. The bridge's `in\step.ps1` was last written at 10:57, by the block before it. So the block hadn't started: `Tee-Object` creates its file as the pipeline starts.

## Cause

Not confirmed. The console output wasn't captured. The block had parsed clean as text. It was the first block in the session with a single-quoted here-string (`$cmd = @' … '@`, the step for the bridge), whose closing `'@` has to start its line. The likeliest cause is that the paste moved that line, so the block didn't parse and nothing ran. The other possibility is that it was run in another account, where `$HOME` puts the output in a profile Claude can't read.

## Fix

The same block, saved by Claude as a file it had parsed, was run with `& '<path>\fu111-5.ps1'` from an unelevated PowerShell as `alice`. It ran, and the output file appeared. The rest of the session's blocks were run the same way.

The `fu111-*.txt` outputs named here were deleted on 2026-12-10, once recorded.
