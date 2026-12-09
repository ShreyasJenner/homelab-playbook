# `stacks.sh update` was denied the Docker socket

- **Date:** 2026-12-08
- **Status:** resolved
- **Service:** `stacks.sh` (the update script), on [homelab](../hosts/homelab.md)
- **Runbook:** [Updating containers](../runbooks/updating-containers.md)
- **Source:** verified on homelab, 2026-12-08, during follow-up 101 (`~/fu101-3.txt`, `~/fu101-debug-1.txt`).

## Symptom

`./stacks.sh update <18 stacks>` failed on every stack, and on the prune, with

```
permission denied while trying to connect to the docker API at unix:///var/run/docker.sock
!! gitea failed
```

and `exit: 1`. Nothing was pulled or recreated.

## Cause

The script runs `docker compose` (line 98) and `docker image prune -f` (line 119) with no `sudo`. `alice` isn't in the `docker` group, so only root can use the socket. The runbook said to run `./stacks.sh update`, without `sudo`, which can't have worked as written. Shell history has only one earlier run, also without `sudo`.

## Ruled out

Probe `~/fu101-debug-1.txt`:
- **Added to the group, but not in this login yet:** `getent group docker` printed `docker:x:989:`, with no members.
- **Socket permissions or another Docker endpoint:** the socket is `srw-rw---- root docker`, as expected, and `DOCKER_HOST` was unset.
- **The script switches user:** it has no `sudo`, `sudo -u` or `su`.

## Fix

Run the script with `sudo`, as every other `docker` command in the Playbook is: `cd ~/docker && sudo ./stacks.sh update …`. That's safe, because the script finds its stacks from its own path (`ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"`, line 9), not from `$HOME`, which is `/root` under `sudo`. Before the run, no live stack's compose file or `.env` used `~/` or `$HOME` (checked with `grep -o` on 2026-12-08), so Compose under `sudo` resolves the same paths. The rerun updated all 18 stacks with `exit: 0`.

`alice` was not added to the `docker` group: membership gives root on the host without a password.

The runbook and the host page now say `sudo ./stacks.sh`.
