# The first HTTPS push to Gitea fails, and the retry works

- **Date:** 2026-11-28 (happening since the Surface's Windows clones were set up on 2026-11-22)
- **Status:** resolved (workaround: the Surface's Windows clones moved to SSH)
- **Service:** [Gitea](../services/gitea.md)
- **Runbook:** [Gitea HTTPS push fails with "Failed to authenticate user"](../runbooks/gitea-https-push-fails-authentication.md)

## Symptom

On the Surface's Windows, in both accounts (`alice` and `ShreyasJenner`), the first `git push` of a session failed:

```
remote: Failed to authenticate user
fatal: Authentication failed for 'https://gitea.example.com/ShreyasJenner/homeserver-repo.git/'
```

Running the same `git push` again worked, with no prompt. It had happened since the clones were made (2026-11-22, follow-ups 65 and 72).

## Cause

Git Credential Manager (GCM 2.9.1, bundled with Git for Windows 2.56.1) recognises Gitea on its own and signs in with OAuth. The trace says `Using universal Gitea OAuth configuration`, with Gitea's pre-registered client `e90ee53c-94e2-48ac-9358-a874fb9e0662`. Nothing in git config asks for this. It stores two entries in Windows Credential Manager: `git:https://gitea.example.com` (user `OAUTH_USER`, the access token) and `git:https://refresh_token.gitea.example.com`.

Gitea's OAuth access tokens last **1 hour** (`[oauth2] ACCESS_TOKEN_EXPIRATION_TIME` default 3600 s; refresh tokens 730 h). GCM hands git the stored access token without checking its age. Once the token is over an hour old:

1. Gitea rejects it with "Failed to authenticate user".
2. git runs `credential erase`, so GCM deletes the access token, and the push fails.
3. The next push finds no access token. GCM gets a new one with the refresh token, with no window, and the push works.

This is a GCM limitation, not a fault in the homelab.

## What was ruled out, and how

- **A second credential helper, or an old stored password:** `git config --show-origin --get-all credential.helper` listed only `manager` (system gitconfig), and `cmdkey /list` showed a single Gitea entry, the OAuth one.
- **Something specific to a PowerShell window or account:** both accounts had it, and the failure was reproduced in a fresh, non-interactive process. What triggered it was the token's age.
- **Gitea or Caddy refusing at random:** a traced `git ls-remote` 2 minutes after a push worked on the first try. Two traced runs at 16:58, with the token about 2 h 50 min old, failed and then worked, as predicted. The first trace shows `Existing credential found` → `erase`. The second shows the Gitea OAuth configuration used to get a new token, with `GCM_INTERACTIVE=never` set, so no window could have opened.

## Fix

Both Windows accounts on the Surface now push over SSH, through the `gitea` alias. That takes GCM out of the picture:

- **`alice`:** new key `~/.ssh/id_gitea` (`SHA256:nIru…`, comment `alice@laptop-3 gitea`), added to Gitea account **bob** as `alice@laptop-3`. `ssh -T gitea` says "Hi there, bob!". Remote `git@gitea:ShreyasJenner/homeserver-repo.git`. `ls-remote` and `push --dry-run` work.
- **`ShreyasJenner`:** new key `~/.ssh/id_gitea` (comment `ShreyasJenner@laptop-3 gitea`), added to Gitea account **ShreyasJenner** as `ShreyasJenner@laptop-3`. `ssh -T gitea` says "Hi there, ShreyasJenner!". The clone at `C:\Users\ShreyasJenner\Desktop\dev\gitea\homeserver-repo` was switched to SSH, and `ls-remote` works. The dry run was rejected only with `fetch first` (the clone was behind), which is past the write-access check.
- **Gitea's SSH host key**, checked against `/data/ssh` in the container: ED25519 `SHA256:hETaxYMDaj+6pies2qmI9XuT8KSlVAfAuFveAUTyj8I`. In `ShreyasJenner`, `ssh-keyscan` returned nothing, so the key was saved by the first `ssh -T`. It was then checked against that fingerprint before the remote was switched.
- **Backups:** `~/.ssh/config.bak-20261128`, `~/.ssh/known_hosts.bak-20261128` and `.git/config.bak-20261128` in each account.
- **Undo:** `git remote set-url origin https://gitea.example.com/ShreyasJenner/homeserver-repo.git`.

The GCM OAuth entries remain in `alice`'s Windows Credential Manager, unused.

**Not done:** raising `ACCESS_TOKEN_EXPIRATION_TIME` in `app.ini`. It would have made every OAuth token last longer, the failure would still have come back when the new lifetime ran out, and editing `app.ini` caused [an outage on 2026-10-24](2026-10-24-gitea-down-after-app-ini-edits.md).

Output: `C:\Users\Public\Documents\gitea-ssh-{2,3,4}-shreyasjenner.txt` on the Surface, and `~/gitea-ssh-1-hostkey.txt` on homelab.
