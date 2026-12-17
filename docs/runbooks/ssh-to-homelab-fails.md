# Can't SSH into homelab

sshd is on port **2207**, key only, reached over the tailnet ([homelab § SSH](../hosts/homelab.md#ssh)). Each device and **each user account** on a device has its own key and its own `~/.ssh/config` alias.

## Symptom

One of:
- `connect to host homelab port 22: Connection refused`
- `Permission denied (publickey)`
- `Bad permissions` / `Bad owner or permissions on …/.ssh/config` (Windows)
- a timeout

## Check

On the client, as the account that failed. Windows PowerShell:

```powershell
$null = New-Item -ItemType Directory -Force "$HOME\paste-out"; & {
  $env:COMPUTERNAME; whoami; $HOME
  Test-Path "$HOME\.ssh\config"
  ssh -G homelab | Select-String -Pattern '^(hostname|port|user|identityfile) '
  (Get-Command ssh -All).Source
  Test-NetConnection homelab.tail0000.ts.net -Port 2207 | Select-Object RemoteAddress,TcpTestSucceeded
} 2>&1 | Tee-Object "$HOME\paste-out\ssh-check.txt"
```

Linux (use the alias that device has, such as `homeserver` on the Surface's Linux):

```bash
mkdir -p ~/paste-out; { hostname; whoami; ssh -G homeserver | grep -E '^(hostname|port|user|identityfile) '; nc -zv homelab.tail0000.ts.net 2207; } 2>&1 | tee ~/paste-out/ssh-check.txt
```

Then `ssh -v -o BatchMode=yes <alias> true` shows which keys were offered and how far it got.

## Likely causes

| Output | Cause |
|---|---|
| `ssh -G` says `port 22` | This account has no `Host` alias: wrong user account, or a fresh account or device ([2026-11-22, bob](../incidents/2026-11-22-omen-bob-ssh-port-22.md)) |
| `Bad permissions … for user: <other account>` | On Windows, another account has rights on `~/.ssh` (often inherited from the profile folder) |
| `port 2207` but `Permission denied (publickey)` | This account's key isn't in `authorized_keys` ([2026-11-22, the Omen's Windows](../incidents/2026-11-22-omen-windows-no-ssh-key.md)), or ssh tried the wrong key because the full host name was used instead of the alias |
| `TcpTestSucceeded : False` / `nc` fails | Tailscale is off on either end, or sshd is down: check from another device |

## Fix

- **No alias or no key for this account:** follow "Adding a device" on the [host page](../hosts/homelab.md#ssh). A new account on a known device counts as a new device: give it its own key, not a copy of another account's.
- **Windows bad permissions:** cut inheritance on `.ssh` only, after saving the old permissions:
  ```powershell
  icacls "$HOME\.ssh" /save "$HOME\ssh-acl.bak-YYYYMMDD.txt" /t
  icacls "$HOME\.ssh" /inheritance:r /grant:r "SYSTEM:(OI)(CI)F" "Administrators:(OI)(CI)F" "$($env:USERNAME):(OI)(CI)F"
  ```
  Undo: `icacls $HOME /restore "$HOME\ssh-acl.bak-YYYYMMDD.txt"`.
- **Wrong key tried:** connect with the alias (`ssh homelab` on either laptop's Windows, `ssh homeserver` on the Surface's Linux).

## Related incidents

- [2026-11-22: bob's Windows account on the Omen had no SSH config](../incidents/2026-11-22-omen-bob-ssh-port-22.md)
- [2026-11-22: the Omen's Windows had no key on the server](../incidents/2026-11-22-omen-windows-no-ssh-key.md)
