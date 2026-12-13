# 9-nine stayed invisible after its Sunshine entry was started at the sign-in screen

- **Date:** 2026-11-29
- **Status:** resolved (2026-11-29, by an advisory: sign in first, then start a VN entry)
- **Service:** [Sunshine](../services/sunshine.md) (on the Surface's Windows), with 9-nine- Episode 1
- **Runbook:** none for the invisible window (one-off, found during follow-up 85 (c), the reboot test). For the skipped backup: [Ludusavi asks whether to restore or back up older data](../runbooks/ludusavi-downgrade-prompt.md)

## Symptom

After a reboot, the user started the 9-nine entry from VoidLink.
- **First:** the stream showed Windows' sign-in screen, and the user signed in through it. After that, only Ludusavi's terminal window and VS Code were visible.
- **The game never showed,** even when it was brought to the foreground.
- **The way out was VoidLink's Quit App,** which brought the panel back.

## Cause

Not debugged further, at the user's choice.
- **Seen from here during the stream:** `nine_kokoiro.exe` was running with its window "9-nine-:Episode1" at 0,0 → 1920×1080 on the only active display (the VDD). It wasn't minimized and was visible. The foreground was VS Code.
- **The most likely reading** (from the user's account, Unverified): the game started on a locked desktop and never drew once the session was unlocked.
- **The same entry worked earlier that day:** started in a signed-in session at 19:30, it played normally.

## What Quit App did

Sunshine's log:
- **19:41:42:** `CLIENT DISCONNECTED`. Sunshine asked the app to close, and the game wrote its system files (`datasc.ksd`, `datasu.ksd`) at 19:41:45.
- **19:41:50:** `App did not fully exit within the timeout. Terminating the app's remaining processes.` The entry's `exit-timeout` is 5 s. Ludusavi was killed with the game, so **no backup was made**.

**What was at risk:** the live save folder was newer than the latest backup (19:31:22), but no numbered save slot had changed. Left alone, the next wrapped launch would have met the backup as a downgrade (`--ask-downgrade`), and accepting it would have rolled those files back.

## Fix

- **A manual backup** of 9-nine (`ludusavi backup --force "9-nine-:Episode 1"`), so the backup matches the live saves again. It made `backup-20261130T034444Z` at 19:44:44, a full backup of 20.73 MiB (`~\fu85-c-9nine-backup.txt`, deleted on 2026-12-12).
- **An advisory on the Sunshine page:** sign in first (at the laptop, or through **Desktop**), then start a VN entry. Quit from inside the VN, never with Quit App while it runs.
- **Not done:** a longer `exit-timeout` might let Ludusavi finish its backup after a Quit App, but it's untested.

## Lesson

Start a VN entry only in a signed-in, unlocked session. Quit App while a wrapped game runs is not a safe exit: it skips the backup.
