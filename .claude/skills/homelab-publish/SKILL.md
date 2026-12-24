---
name: homelab-publish
description: Publish a side project to GitHub as it is, behind its tests and the audit, and leave it ready for the user to push.
disable-model-invocation: true
argument-hint: "[project, e.g. telegraph]"
---

A **side project**, such as telegraph, goes to GitHub with its own commits unchanged (ADR 0006): its repo holds no deployment details, so there's nothing to swap for a stand-in. The gate is the audit, [`homelab-audit`](../homelab-audit/SKILL.md), with the project as its target. The user pushes; this skill stops at the push command.

The project is the argument. Its entry in [`../homelab-audit/projects.txt`](../homelab-audit/projects.txt) gives its clone, its GitHub remote, its test command, what was last published and the false alarms already accepted. `audit.py` below means `python3 -I .claude/skills/homelab-audit/audit.py --target <project>`. Its audited commit and its findings left for later are its sections of [`../homelab-mirror/audited.txt`](../homelab-mirror/audited.txt) and [`../homelab-mirror/open.md`](../homelab-mirror/open.md), both in the Playbook.

## Steps

1. **The project.** Check that the project has an entry in `projects.txt`, that its clone has `main` checked out with nothing uncommitted (`git -C <clone> status --porcelain` prints nothing), and that its `main` is the one on its Gitea remote. With no entry, ask the user for the fields and add one.

   Done when the clone is clean, on `main`, and has nothing that Gitea lacks.
2. **Open findings.** Show the findings in the project's section of `open.md` to the user. A project with no section gets one, holding `None.` For each one they choose: fix it now, keep it open, or accept it. A blocking finding can't stay open. Take the ones fixed now or accepted out of `open.md`, leaving `None.` when the section is empty.

   Done when each open finding has a choice and no blocking finding stays open.
3. **Tests.** Run the project's `test` command in its clone. A failure is the project's own bug: stop, and leave the fix to a session opened in that repo.

   Done when the tests pass.
4. **Check.** Run `audit.py check`. Each line it prints but the `accepted:` ones blocks. Fix each one as `homelab-audit`'s step 5 says for a project:
   - a missing or wrong `github` remote: the user creates the GitHub repo, empty, if it doesn't exist, and adds the remote with the command the line gives;
   - a real value: it comes out of the project's history, through a rewrite, in a session opened in that repo;
   - a false alarm: the user accepts it into `projects.txt`.

   Done when it prints `Leak check: clean.`
5. **Read.** Run `audit.py diff <scratchpad>/read`. What it prints decides the reading:
   - **No audited commit**: run a full audit, following `homelab-audit` with the project as its target, in this session. Its decisions step settles its findings, so skip to step 6 once it gives its verdict, or stop if it's not safe.
   - **`NEW CATEGORY`**: a category read for each, then the diff review.
   - Otherwise, the **diff review**.

   Dispatch each reading to a fresh `general-purpose` subagent, with absolute paths:

       Run the <diff review | category read for "<category>"> of the side project <project>. Read <audit skill dir>/READING.md and follow its rules, its "Side projects" section and its "<Diff review | Category read>" section. The Hidden list is <mirror skill dir>/hidden.md. The reading is in <read dir>; the checkout is <clone>. Write your findings to <read dir>/<diff | category-N>.md as you go, and end with them.

   A category read needs the full reading in a directory of its own: run `audit.py prepare <scratchpad>/read-full`, and give it that as its reading directory.

   Then put the findings to the user, each with its fix:
   - **blocking**: fixed as in step 4, then checked at its places with step 4 again.
   - **fix**: the user chooses now (as blocking), later (append it to the project's section of `open.md` in the finding format), or accept.
   - **minor**: report it; nothing to decide.

   An accepted finding goes into `hidden.md` at once, under its category's "published beside it", in the shape of the entries there.

   Done when every reading has finished, and every blocking finding is fixed and checked.
6. **Mark and hand over.** Run `audit.py mark`, so the next diff review starts from this commit (a full audit has already marked it). It writes `audited.txt`: commit it, and `open.md` if it changed, following AGENTS.md's committing rules. Then give the user the push command, which pushes `main` and the tags on it, each by name (`git -C <clone> tag --merged main` lists them):

       git -C <clone> push github main <tag>...

   Add `--force-with-lease` only when a fix rewrote commits already on GitHub, and say so.

   Done when the user has the push command.
7. **Record.** Once the user says the push went through, set `published:` in `projects.txt` to the pushed commit's short hash and the date, and record the same on the project's Playbook service page, with its GitHub URL. Commit them, with `hidden.md` if it changed, following AGENTS.md's committing rules.

   Done when `projects.txt` and the service page name the published commit.
