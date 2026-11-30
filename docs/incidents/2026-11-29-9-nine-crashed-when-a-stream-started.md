# 9-nine crashed when a Sunshine stream started under it

- **Date:** 2026-11-29
- **Status:** resolved (2026-11-29, by a rule: connect first, then start the VN)
- **Service:** [Sunshine](../services/sunshine.md) (on the Surface's Windows), with 9-nine- Episode 1
- **Runbook:** none (one-off, found during follow-up 85 (b))

## Symptom

9-nine- Episode 1 was running full screen on the panel, in `alice`. A stream was then started from VoidLink, and the game closed with a message that it "tried to modify a virtual resource it does not have access to" (user's paraphrase; the exact text wasn't kept).

## Cause

Most likely the display switch under the running game. That's my reading of the timing; the crash wasn't reproduced.
- **17:00:59:** Sunshine started the session. With `ensure_only_display`, the panel was deactivated and the VDD became the only display at 1920×1080.
- **17:01:17:** Windows' Application log has `Application Error`: `nine_kokoiro.exe` 1.2.0.3, exception `0xc0000005` (access violation) in `ntdll.dll`. The game's message describes the same thing: a write to memory it no longer had access to.
- **Why it's plausible:** 9-nine's KiriKiri build dates from 2017. In full screen it holds the panel's display mode, and that display vanished under it.
- **Not checked:** windowed mode, and other VNs started before a stream.

## Fix

No change to the setup. The rule, now on the Sunshine page under Playing a VN: **connect first, then start the VN, and quit the VN before Quit App.** A second 9-nine session, started during the stream, ran normally and ended with its backup at 17:06.

Nothing was lost. Ludusavi's wrap backed up when the game exited (17:01:30), and saves are made in-game, so only progress since the last save was at risk. Per-VN app entries in Sunshine (follow-up 85 (h)) would enforce the order: the VN would start only after the display switch.

## Lesson

Any change Sunshine makes to the displays, at stream start or on Quit App, can break a program that's holding the old display, most of all an old engine in full screen. Start such programs inside the stream.
