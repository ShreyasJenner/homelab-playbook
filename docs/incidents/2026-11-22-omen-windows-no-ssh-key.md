# The Omen's Windows couldn't SSH into homelab

- **Date:** 2026-11-22
- **Status:** resolved
- **Service:** SSH on [homelab](../hosts/homelab.md) (port 2207)
- **Runbook:** [Can't SSH into homelab](../runbooks/ssh-to-homelab-fails.md) (written after the [second failure the same day](2026-11-22-omen-bob-ssh-port-22.md)). The steps for a new device are in [homelab § SSH](../hosts/homelab.md#ssh).

## Symptom

Only the Linux laptops could SSH into homelab. The Omen's Windows (`desktop-pc`, the account `guest`) had never been set up for it. The user expected a login to fail for lack of a key.

## Cause

None of the Omen's Windows keys was in `~/.ssh/authorized_keys`. Its only key was an RSA key it uses for another server (`SHA256:j9Wk…`), and the server's list doesn't include it. sshd is key-only (`passwordauthentication no`), so the Omen couldn't install a key itself with a password login.

## Ruled out

- **Not on the tailnet:** `desktop-pc` was `active; direct` in `tailscale status`, and `Test-NetConnection … -Port 2207` gave `TcpTestSucceeded : True` to `192.0.2.10`.
- **An sshd restriction:** `sshd -T` showed no `allowusers` or `allowgroups` line, `authenticationmethods any`, and `authorizedkeysfile .ssh/authorized_keys .ssh/authorized_keys2`.
- **No SSH client:** `ssh -V` printed `OpenSSH_for_Windows_9.5p2, LibreSSL 3.8.2`.

## Fix

1. On the Omen: `ssh-keygen -t ed25519 -C "guest@desktop-pc" -f ~/.ssh/id_ed25519_homelab` (`SHA256:0PCg…`). It's a separate key, so the existing RSA key stays as it is.
2. Sent the `.pub` to the Surface's Linux (`laptop-1`) with Taildrop: `tailscale file cp … laptop-1:`, then `sudo tailscale file get ~/` on the Surface.
3. From the Surface: `ssh homeserver '…cp -p ~/.ssh/authorized_keys ~/.ssh/authorized_keys.bak-20261122…; cat >> ~/.ssh/authorized_keys' < ~/id_ed25519_homelab.pub`. The command makes sure the file ends in a newline before appending. Afterwards `ssh-keygen -lf` listed five keys, the four from before intact.
4. On the Omen: backed up `~/.ssh/config` to `config.bak-20261122` and added `Host homelab` (HostName `homelab.tail0000.ts.net`, Port 2207, User `alice`, that IdentityFile, `IdentitiesOnly yes`).
5. Before the first login, the host key the Omen was offered (`ssh -v -o BatchMode=yes homelab true`) was compared with `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`, which step 3 had read over the Surface's trusted login. They matched. The user then logged in with `ssh homelab`.

## Pitfalls found on the way

- **From the Surface, `alice@homelab.tail0000.ts.net` is refused** (`Permission denied (publickey)`). Its working key is `~/.ssh/id_homelab`, which only the `homeserver` alias names. The full host name makes ssh try only the default `id_*` files, which don't exist, plus the agent's GitHub key, which the server doesn't have. Use `ssh homeserver`.
- **Windows OpenSSH 9.5's `ssh-keyscan` can't read this server's host key** (`choose_kex: unsupported KEX method sntrup761x25519-sha512@openssh.com`). The `ssh` client itself negotiates `curve25519-sha256` and works. To see the host key from Windows, use `ssh -v -o BatchMode=yes <host> true` and read the `Server host key:` line.

## Found on the way, then fixed

The server had a fifth key, commented with the owner's Gmail address (`SHA256:7mfx…`). It wasn't on the Omen's Windows, its WSL Ubuntu (no `~/.ssh`), or the Surface's Linux; the Surface's Gmail-commented key is a different one (`SHA256:3nzx…`, for GitHub). The ssh journal, which goes back to 2026-07-18, had no login with it from any address. It was removed the same day (follow-up 54), leaving four keys. Backup: `~/.ssh/authorized_keys.bak-20261122-54`.
