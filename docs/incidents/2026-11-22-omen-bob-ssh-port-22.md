# bob's Windows account on the Omen couldn't SSH into homelab

- **Date:** 2026-11-22
- **Status:** resolved
- **Service:** SSH on [homelab](../hosts/homelab.md) (port 2207)
- **Runbook:** [Can't SSH into homelab](../runbooks/ssh-to-homelab-fails.md)

## Symptom

From the Omen's Windows, `ssh homelab` printed `ssh: connect to host homelab port 22: Connection refused`. The same command had worked earlier that day. This time it ran as the Windows account `alice`, not `guest`.

The user has two accounts on each machine: ShreyasJenner for dev work and bob for leisure. On the Omen's Windows, ShreyasJenner is the local account `guest` (full name "Shreyas Jenner") and bob is `alice`. bob has this repo and some dev services too, because problems with the leisure services usually turn up while using it.

## Cause

The earlier fix ([2026-11-22](2026-11-22-omen-windows-no-ssh-key.md)) set up only `guest`. `alice` had no `C:\Users\alice\.ssh` folder at all. Without a `Host homelab` entry, `ssh -G homelab` resolved to `port 22`, `user alice`, the bare name `homelab` and the default key files. sshd listens only on 2207, so port 22 was refused.

## Ruled out

- **The tailnet or sshd:** `Test-NetConnection homelab.tail0000.ts.net -Port 2207` gave `TcpTestSucceeded : True` to `192.0.2.10`.
- **Another ssh binary:** `Get-Command ssh -All` gave only `C:\Windows\System32\OpenSSH\ssh.exe`.
- **A broken config file:** there wasn't one (`Test-Path` was `False`).

## Fix

1. As `alice`: `ssh-keygen -t ed25519 -C "alice@desktop-pc" -f ~/.ssh/id_ed25519_homelab` (`SHA256:C961…`). It gets its own key instead of a copy of `guest`'s, so either account's access can be removed on its own. Then the same `Host homelab` block as `guest`'s (HostName `homelab.tail0000.ts.net`, Port 2207, User `alice`, that IdentityFile, `IdentitiesOnly yes`), written with `[IO.File]::WriteAllText` so it has no BOM.
2. **`Bad permissions. Try removing permissions for user: DESKTOP-PC\\guest … on file C:/Users/alice/.ssh/config`.** `C:\Users\alice` grants `guest` Full Control (`(OI)(CI)(F)`), and `.ssh` inherited it. The private key itself was fine, because `ssh-keygen` gives it explicit permissions. Inheritance on `.ssh` was cut: `icacls C:\Users\alice\.ssh /inheritance:r /grant:r "SYSTEM:(OI)(CI)F" "Administrators:(OI)(CI)F" "alice:(OI)(CI)F"`, after `icacls … /save C:\Users\alice\ssh-acl.bak-20261122.txt /t`. Then `ssh -G` showed `port 2207` and `user alice`.
3. The `.pub` went through `C:\Users\Public` (deleted afterwards). As `guest`, it was piped to `ssh homelab`, which backed up `authorized_keys` to `authorized_keys.bak-20261122-alice`, made sure the file ended in a newline, and appended the key with `tr -d \\r`. `ssh-keygen -lf` then listed five keys: the four from before, unchanged, plus `alice@desktop-pc`.
4. The host key `alice` was offered (`ssh -v -o BatchMode=yes homelab true`: `SHA256:SKyc…`) matched `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`, read over `guest`'s login in step 3. After that, a login with `-o StrictHostKeyChecking=accept-new` printed `alice` / `homelab`.

## Found on the way

- **The `guest` grant on `C:\Users\alice` was a mistake** (user). Every folder in bob's profile inherits it, so the dev account can read and change all of it, `AppData` and this repo included. Left for follow-up 55, because something in `guest` might depend on it. **Removed on 2026-12-10** (follow-up 55, done): nothing in `guest` depended on it, and `guest` unelevated now gets "Access is denied" on `C:\Users\alice`. `.ssh` keeps the permissions set here. Verified 2026-12-10.
