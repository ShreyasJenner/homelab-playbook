# Restic's password prompt failed inside a `tee` block

- **Date:** 2026-11-24
- **Status:** resolved
- **Service:** Restic backup
- **Runbook:** none (one-off)
- **Source:** verified on homelab, 2026-11-24 (`~/fu5-vaultwarden-copy.txt`, deleted on 2026-12-07).

## Symptom

Follow-up 5 tested the Vaultwarden copy of the restic password by running restic without `--password-file`, so that it would prompt for the password. The command was inside the usual `{ … } 2>&1 | tee ~/fu5-vaultwarden-copy.txt` block. Restic printed `unable to get terminal state: inappropriate ioctl for device` three times, then `Fatal: unable to read password`, and exited 1. No prompt appeared, so the copy was never tested. The block's `|| echo "… WRONG"` reported the copy as wrong, which was misleading.

## Cause

The prompt needs a terminal. With stdout and stderr going into the pipe to `tee`, restic couldn't get the terminal state, and gave up before reading a password. A wrong password exits 12, not 1.

## Fix

Run the prompting command outside the `tee` block, and `tee` only its exit code. Then the prompt appeared, and the Vaultwarden copy and the Proton Drive copy both opened the repo with exit 0. The [Restic page](../services/restic.md#running-restic-by-hand) has the command and the warning.
