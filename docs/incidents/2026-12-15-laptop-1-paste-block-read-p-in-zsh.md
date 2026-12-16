# A paste block on `laptop-1` used bash's `read -p`, but Konsole runs zsh

- **Date:** 2026-12-15
- **Status:** resolved
- **Service:** [Telegraph](../services/telegraph.md) (the client install on `laptop-1`, follow-up 123)
- **Runbook:** none (first occurrence)

## Symptom

Follow-up 123's first block on `laptop-1` (`~/fu123-rl-1.txt`) did its backups, the hook script, the hooks and the MCP server, but never asked for the token. Its output showed `read: -p: no coprocess`, then `TOKEN REJECTED: 0 characters`, and no `~/.config/environment.d/telegraph.conf`. Every check after that failed with `401` and `Missing environment variables: TELEGRAPH_TOKEN`.

## Cause

The block was written for bash, because `alice`'s login shell is `/usr/bin/bash` and so is `$SHELL` in VS Code. But Konsole on `laptop-1` starts zsh (`~/.zshrc`; there's no `~/.zprofile`). In zsh, `read -p` reads from a coprocess, not a prompt, so it failed and left the variable empty. The block's 48-character check then refused to write the file, which is the safe way for it to fail. The rest of the block was valid in both shells, so it ran.

## Fix

The environment step was run again on its own (`~/fu123-rl-2.txt`), with a prompt that works in both shells: `printf` the prompt to stderr, then `stty -echo; IFS= read -r TOK; stty echo`, and the check done with `grep -Eqx '[A-Za-z0-9]{48}'` instead of `[[ =~ ]]`. Before it was handed over, it passed both `bash -n` and `zsh -n`. It wrote the file, mode `600`, and the checks passed.

Since 2026-12-15 it's a rule for every block on `laptop-1`, in `AGENTS.md` § Paste blocks: the block must run in both shells, and pass `bash -n` and `zsh -n` before it's handed over ([Surface § Linux](../hosts/surface.md#linux-laptop-1)).
