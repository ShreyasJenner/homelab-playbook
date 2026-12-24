# An AcctBridge step hung for 19 minutes on `ssh` without `-n`

- **Date:** 2026-12-23
- **Status:** resolved (2026-12-23). The same login with `ssh -n` returned in seconds, and the step's other work was done.
- **Service:** AcctBridge on the Surface ([surface § Accounts](../hosts/surface.md#accounts)), while installing `getsetup` ([Syncthing § getsetup](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup))
- **Runbook:** none (first time)

## Symptom

The step that made `ShreyasJenner`'s `Desktop\Get game setup.lnk` was started from `alice` at 21:48:22 with `tools\acctbridge-run.ps1 -Target ShreyasJenner -File … -TimeoutSec 1800`. The runner reached the step within 3 seconds (`out\step.txt` was created at 21:48:25). The step's first real command was `ssh -o BatchMode=yes -o ConnectTimeout=10 homelab true`. At 22:05 that `ssh.exe` was still running, and `out\step.txt` was still empty. The shortcut, which came after it, wasn't made.

`Get-NetTCPConnection -OwningProcess <ssh's PID>` showed one connection, `192.0.2.12` → `192.0.2.10:2207` (homelab's sshd), in **CloseWait**. So homelab had already closed its side, and the local `ssh` hadn't. `Stop-Process` from `alice` unelevated got "Access is denied", since the process belonged to `ShreyasJenner`. At about 22:07 it was stopped from outside the step (exit code −1), and the step went on: the shortcut was made, and the task ended `status=ok end=2026-12-23T22:07:22`.

Transcript: `C:\Users\alice\paste-out\getsetup-surface-3-acctbridge.txt`.

## Cause

`ssh` without `-n` reads its stdin and forwards it to the remote command. In the step, in session 0 with no console, that stdin never reaches end-of-file. So after `true` ran on homelab and the server closed the connection, the local `ssh` kept waiting on stdin and never exited. `ConnectTimeout` covers only the TCP connect, so it didn't help. That the stdin wait is what held it is inferred from the CloseWait state and from `-n` fixing it. Why earlier steps that ran `ssh` didn't hang (`ssh -o BatchMode=yes -T gitea 2>&1 | Select-Object -First 2` on the Surface on 2026-12-07, `ssh homelab` on the Omen in follow-up 55) is Unverified.

The Omen's AcctBridge step for alice's `getsetup` shortcut also took 13 minutes on 2026-12-23, but for a different reason: slow runner startup. That step ran no `ssh`, only `WScript.Shell`. The task started at 17:22:17, the runner created `out\step.txt` at 17:31:57, and `done.txt` said `status=ok` at 17:35:40, so the delay came before the step started (Source: chat with the Omen's session, 2026-12-23, Unverified here; the times are in [Syncthing § getsetup](../services/syncthing.md#getting-a-games-setup-onto-a-laptop-getsetup)).

## Fix

The check was rerun through AcctBridge with `-n`: `ssh -n -o BatchMode=yes -o ConnectTimeout=10 homelab "echo login-ok as $(whoami) on $(hostname)"` printed `login-ok as alice on homelab` with exit code 0, and the step ended `status=ok` at 22:07:51 (`C:\Users\alice\paste-out\getsetup-surface-4-acctbridge.txt`). The Surface's host page now says to give a step's `ssh` `-n`.

`getsetup` itself isn't affected: it runs `ssh` and `sftp` in a terminal window, where stdin is the console.
