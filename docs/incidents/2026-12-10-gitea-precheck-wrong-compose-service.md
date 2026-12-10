# A Gitea pre-check used the wrong compose service name

- **Date:** 2026-12-10
- **Status:** resolved
- **Service:** [Gitea](../services/gitea.md)
- **Runbook:** none
- **Source:** verified on homelab, 2026-12-10, during follow-up 18 (`~/fu18-1-precheck.txt`, `~/fu18-2-change.txt`).

## Symptom

The read-only pre-check for follow-up 18 had to find out whether the container sets any `GITEA__…` variables, because those would overwrite an `app.ini` edit on the next start. The step printed

```
service "gitea" is not running
```

while `sudo docker compose ps` in the same block showed the container `gitea` up for 10 hours. The check found nothing either way.

## Cause

The block ran `sudo docker compose exec -T gitea env`, which takes a **service** name. The stack's compose service is `server` (`sudo docker compose config --services`), and only the container is named `gitea`. The page listed the container name but not the service name.

## Fix

The change block repeated the check with `sudo docker exec gitea env`, which takes the container name. It found no `GITEA__…` variables, and was set to stop before the backup if it found any `[server]` key. The Gitea page now gives both names.
