# Gitea HTTPS push fails with "Failed to authenticate user"

## Symptom

A `git push`, `pull` or `fetch` to `https://gitea.example.com/…` fails with:

```
remote: Failed to authenticate user
fatal: Authentication failed for 'https://gitea.example.com/<owner>/<repo>.git/'
```

Often the next try works, with no prompt.

## Check

On the client, in PowerShell:

```powershell
git remote get-url origin                                   # https:// means GCM is involved; git@gitea: means SSH
git config --show-origin --get-all credential.helper        # expect only "manager"
git config --show-origin --get-regexp '^credential\.'
cmdkey /list | Select-String 'gitea' -Context 0,2           # User OAUTH_USER plus a refresh_token entry = GCM OAuth
git reflog show origin/main --date=iso -n 3                 # when was the last successful network operation?
```

To see what GCM does, trace one read-only call. The trace hides secrets by default, so don't set `GCM_TRACE_SECRETS`:

```powershell
$env:GCM_TRACE = "$env:TEMP\gcm-trace.txt"; $env:GCM_INTERACTIVE = 'never'
git ls-remote origin HEAD; Remove-Item Env:GCM_TRACE, Env:GCM_INTERACTIVE
Select-String -Path "$env:TEMP\gcm-trace.txt" -Pattern 'Arguments:|Existing credential|Erasing|Gitea OAuth'
```

## Likely causes

1. **An expired GCM OAuth access token.** GCM uses Gitea OAuth on its own, and Gitea's access tokens last 1 hour. GCM sends the stored token without checking its age. Tell-tale signs: the failure only comes when the last push was over an hour ago, a retry works, and the trace shows `Existing credential found` → `erase`, then `Using universal Gitea OAuth configuration` on the retry.
2. **A second credential helper, or an old stored password:** more than one `credential.helper`, or more than one Gitea entry in `cmdkey /list`. In that case the retry usually prompts, or keeps failing.
3. **The refresh token has expired too** (730 h, about 30 days, with no use). The retry opens a browser sign-in. Signing in again fixes it.

## Fix

For cause 1, move the clone to SSH. See [Gitea § SSH and clone URLs](../services/gitea.md#ssh-and-clone-urls): a per-account `~/.ssh/id_gitea` key, the `gitea` alias, the key added in Gitea, then:

```powershell
Copy-Item .git\config .git\config.bak-YYYYMMDD
git remote set-url origin git@gitea:<owner>/<repo>.git
git ls-remote origin HEAD
# undo: git remote set-url origin https://gitea.example.com/<owner>/<repo>.git
```

Until then, retrying is safe, because the failed attempt changes nothing on the server.

For cause 2, remove the extra helper or the stale entry. For cause 3, sign in when the browser opens.

## Related incidents

- [2026-11-28: The first HTTPS push to Gitea fails, and the retry works](../incidents/2026-11-28-gitea-first-https-push-fails.md)
