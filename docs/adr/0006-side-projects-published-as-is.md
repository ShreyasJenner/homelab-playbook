# Side projects are published as they are, behind the audit

A side project, such as the telegraph messaging server, keeps no deployment details in its own repo: no hostnames, domain, addresses, tokens or tailnet names. Everything about a deployment comes from environment variables, and lives in the Playbook's service page and on the host. So, unlike the Playbook (ADR 0005), a side project needs no stand-ins, and its own commits go to GitHub unchanged. The gate is `/homelab-publish`, which runs the same audit the Mirror gets (`homelab-audit`) against the same Hidden list, and then hands the push to the owner. We rejected rewriting side projects through `/homelab-mirror`, because there is nothing to swap out. We also rejected a Gitea push mirror to GitHub, because it would publish each commit before any check had seen it.

## Consequences

- **A real value in a side project is a leak.** There's no map to turn it into a stand-in. The fix is to remove it from the project's history: before its first push, or afterwards with a new commit and a `--force-with-lease`, as with the Mirror.
- **One audit, two kinds of targets.** `homelab-audit` (formerly `homelab-mirror-audit`) audits either the Mirror or a project listed in `homelab-audit/projects.txt`. For a project, its first pass is only the leak check, since there is no build to compare. Its other passes, the Hidden list, and "one full audit, then diff reviews" are the same as for the Mirror. Each target keeps its own audited point.
- **The owner pushes, and is published by name.** Commits in a side project use the identity the Mirror already publishes, so the leak check allows exactly one email. Claude prints the push command and never pushes.
- **A side project's Playbook page records what's public.** `/homelab-publish` notes the published commit and date there and in `projects.txt`. The next publish is a diff review from that commit.
