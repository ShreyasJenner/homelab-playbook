# Research: replacing Nextcloud with a file host, a sync tool and an office suite

```
Question:   Which combination of web file host + file sync + office suite should replace Nextcloud
            on homelab, or should Nextcloud stay?
Researched: 2026-12-13, from official docs and their source repos, source code (read at the versions
            named below), release pages, changelogs and GitHub issues. No host access.
Fits:       a new Docker Compose stack on homelab, tailnet-only behind Caddy, next to the running
            Euro-Office and Syncthing containers
```

[Nextcloud](../services/nextcloud.md) 35 serves web files, the Surface's desktop sync and document editing through [Euro-Office](../services/euro-office.md). It also shows five folders of the 4 TB HDD as External storage. They belong to uid 1000, except the top of `backup/vns`, which is `www-data`'s. It feels heavy to use, and it has a long list of server-side incidents. The October round kept it, mainly because editing in an iOS app was a must. **That must-have is gone (user, 2026-12-13)**, and separate services are welcome.

In this note, **Inference** marks a conclusion drawn from code or docs that nobody has tested here. "Not found" means no source was found, not that a feature is missing. Nothing below has been run on the host. Stars and open counts are from the GitHub API on 2026-12-13 ("open" includes PRs) unless marked.

## Summary

**Recommendation: don't switch yet. Trial FileBrowser Quantum + Syncthing + the existing Euro-Office next to Nextcloud, and retire Nextcloud only if every gate [below](#trial-plan) passes.** No option is better than Nextcloud at everything. This one addresses the stated complaints at the lowest cost, but it gives up the trash bin and the per-file version history in the web UI.

1. **First to trial: FileBrowser Quantum + Syncthing + Euro-Office.** One new container that runs as uid 1000 and shows existing folders in place. It is the only replacement examined that has separate public and internal addresses for both sides of the office link, which is the [address rule](../services/euro-office.md#the-address-rule) the homelab already depends on. Users report it working with Euro-Office. Its weak points are real: a browser save overwrites a newer file on disk without checking, and there's no trash and no versioning.
2. **Runner-up: Sync-in + Syncthing + Euro-Office.** A new find. Same idea (existing folders in place), and it supports Euro-Office by name. It adds file locks and a trash for spaces. It costs a MariaDB container, and each side of the office link has a single address, so containers would have to reach Caddy on the host. Swapping it in later changes only the web half.
3. **OpenCloud + Euro-Office, only if the HDD folders can stay out of it.** It has versions, trash and a real sync client with conflict copies. It is a poor fit for existing terabytes of hardlinked media. The user confirmed on 2026-12-13 that they should stay browsable in place, so it stays third.
4. **Staying on Nextcloud is the fallback, and a fair one.** It's the only option with everything already working: versions, trash, External storage, a sync client and Euro-Office. It also changed yesterday: until 2026-12-12 it ran with debug logging, database locks and no background jobs. The user says it's still slow (2026-12-13): about 5 seconds for the first page load, the same before and after those fixes, and slow in general use. Where those seconds go wasn't found, and the user stopped looking on 2026-12-13 ([measurements](#where-the-5-seconds-go-not-found)).

**One problem follows Euro-Office into every option.** An issue opened 2026-12-12 reports that `docker stop` doesn't save open documents, so edits are lost when the container is then recreated ([#669](https://github.com/Euro-Office/DocumentServer/issues/669)). Others report edits lost after a laptop sleeps mid-session ([#361](https://github.com/Euro-Office/DocumentServer/issues/361)) or after a dropped connection while someone else edits ([#583](https://github.com/Euro-Office/DocumentServer/issues/583)). Replacing Nextcloud fixes none of that. The nightly backup stops the containers without recreating them ([Restic](../services/restic.md)), and updates do recreate them. Close documents before either.

## Comparison

| | FileBrowser Quantum + Syncthing | Sync-in + Syncthing | OpenCloud | Nextcloud (stay) |
|---|---|---|---|---|
| **Existing HDD folders in place** | Yes, as "sources" | Yes, as "external locations" | Not properly: no External storage feature | Yes, today |
| **Office with Euro-Office** | Works for users; docs name only ONLYOFFICE | Documented, with a compose file | Community-documented, "not officially supported" | Works today |
| **Internal office addresses** | Separate, both directions | One address per side | One address per side | Separate, both directions |
| **Laptop edit while open in the browser** | Browser save wins, no check | Browser save wins, no check | The replaced copy is kept as a version; not tested | Not researched |
| **Versions / trash** | None / none | None / yes, for spaces | Yes / yes | Yes / yes (on External storage: unverified) |
| **Sync** | Syncthing, conflict copies | Syncthing (its own client: newest wins) | Own client, conflict copies | Own client, conflict copies |
| **Accounts and 2FA** | Per-User folders and rights, TOTP can be enforced | Spaces, rights, TOTP | Spaces and roles; 2FA not researched | Yes, enforced today |
| **Containers to add** | 1 | 2 (with MariaDB) | 1 | 0 |
| **Licence** | Apache-2.0 | AGPL-3.0 | Apache-2.0 | AGPL-3.0 |
| **Latest stable** | v2.1.0, 2026-11-24 | v2.7.0, 2026-11-30 | v9.1.2 (production line), 2026-12-08 | 35.0.3 here |
| **Project size** | 9,600 stars, 251 open, one lead developer | about 2,000 stars, 14 open issues, one lead developer | 6,513 stars, 573 open, a company team | Large |

## FileBrowser Quantum + Syncthing + Euro-Office

[gtsteffaniak/filebrowser](https://github.com/gtsteffaniak/filebrowser) is a fork of the original File Browser, whose repository is now [archived](https://github.com/filebrowser/filebrowser). Stable releases came on 2026-10-09 (2.0.0), 10-13, 10-23 and 11-24 (2.1.0), with betas in between ([releases](https://github.com/gtsteffaniak/filebrowser/releases)). In the past year the lead developer made about 305 commits, and the next person 47 (git log). Code claims are from tag `v2.1.0-stable` unless marked.

### Files and ownership

- The image runs as **uid 1000:1000 by default** ([Docker docs](https://filebrowserquantum.com/en/docs/getting-started/docker/)). That matches Syncthing's `PUID` and nearly all the HDD folders, so the uid 33 permission incidents can't recur in this form (Inference).
- A "source" is any path mounted into the container. Each User gets a folder scope per source, with separate view, download, modify, create and delete rights ([users](https://filebrowserquantum.com/en/docs/configuration/users/)). TOTP exists, and `enforcedOtp` requires it for every password login ([password auth](https://filebrowserquantum.com/en/docs/configuration/authentication/password/)).
- **Outside changes:** opening a folder reads the disk and refreshes the index for it (Inference, from [`files.go`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/adapters/fs/files/files.go)). Search and folder sizes come from an index that rescans every 5 minutes to 12 hours. Quick scans miss edits to existing files ([indexing](https://filebrowserquantum.com/en/docs/features/indexing/)). There's nothing like `files:scan` to run by hand or get stuck. A source can be left out of the index with a `viewable: true` rule ([rules](https://filebrowserquantum.com/en/docs/advanced/source-configuration/conditional-rules/)).

### Office link

- `integrations.office.url` is the browser's address and `integrations.office.internalUrl` the server's. `http.internalUrl` is the address Euro-Office calls back on ([office docs](https://filebrowserquantum.com/en/docs/integrations/office/about/)). The save handler checks that the download link is on the public host, then rewrites it to the internal one ([`onlyOffice.go`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/web/onlyOffice.go#L413)). So the wiring copies today's: join the `office` network, then use `http://euro-office/` and `http://<filebrowser>/`.
- **Euro-Office works with it, according to users.** [#2874](https://github.com/gtsteffaniak/filebrowser/issues/2874) is about Euro-Office: it worked on v1, broke for a day in 1.5.4 and 2.0.3-beta, and was fixed. One reporter confirmed the fix; another still had a blank page on 2.0.4-beta, with no follow-up. The docs list only ONLYOFFICE as supported.
- **Co-editing:** the docs list real-time collaboration. Everyone who opens a file gets the same session key, so they join one session (Inference, from code).
- On a phone it asks for the editor's mobile layout ([`OnlyOfficeEditor.vue`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/frontend/src/views/files/OnlyOfficeEditor.vue)). Whether Euro-Office then lets you edit in Safari is not found.

### Saving: what the code does

1. **The session key isn't tied to the file's content.** ONLYOFFICE's API says a known key is served from the editor's cache, so the key must change after every edit ([API](https://api.onlyoffice.com/docs/docs-api/usage-api/config/document/)). FileBrowser makes a key from the path and the current time, keeps it in memory for up to 48 hours, and drops it when the editor reports the document closed ([`generateOfficeId`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/adapters/fs/files/files.go#L433), [`cache.go`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/utils/cache.go)). The plain stale-reopen bug was real and is fixed ([#2578](https://github.com/gtsteffaniak/filebrowser/issues/2578)). **Inference:** if the "closed" message never arrives, a later change by Syncthing can still open as the old copy, until the key expires or the container restarts.
2. **A save doesn't check whether the file changed on disk.** It checks the key, the User's rights and that the file still exists. Then it empties the file and writes it in place ([`writeFile`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/adapters/fs/files/files.go#L993)).
3. **A restart ends every open session.** The keys are only in memory, and an unknown key is refused ([`validateOnlyOfficeCallbackKey`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/internal/web/onlyOffice.go#L912)). **Inference:** a document left open through the 02:30 backup can't be saved afterwards.
4. **The save link carries the User's login token**, which lasts 2 hours by default ([`config.go`](https://github.com/gtsteffaniak/filebrowser/blob/v2.1.0-stable/backend/pkg/settings/config.go#L928)). **Inference:** a document open for longer may fail to save, unless `auth.tokenExpirationHours` is raised. The trial must test this.

The 2.2 beta adds Collabora, and that path does refuse a save when the file changed underneath ([`wopi.go`](https://github.com/gtsteffaniak/filebrowser/blob/v2.2.1-beta/backend/internal/web/wopi.go)). It doesn't help here, because [Collabora crashed on this host](../services/collabora.md).

### A file edited in both places

- **Both sides edited while apart:** Syncthing keeps both, renaming the older one to `.sync-conflict-…`, and the copy reaches every device ([syncing](https://docs.syncthing.net/users/syncing.html)).
- **Laptop edit arrives while the document is open in the browser:** the browser's save replaces it (point 2). Syncthing sees an ordinary newer edit and sends it to the laptop, with **no conflict copy** (Inference).
- **The safety net is Syncthing's file versioning, on both ends.** It only keeps old copies of changes received *from another device* ([versioning](https://docs.syncthing.net/users/versioning.html)). So homelab keeps what a laptop edit replaced, and the laptop keeps what a browser edit replaced. Turning it on at only one end leaves the case above uncovered.
- Two browser edits in a row leave no version on the server, only on a laptop that was online between them. Otherwise only restic's nightly copy remains.

### Other points

- **No trash and no versions in the app.** Trash is on the list of "unplanned feature possibilities" ([roadmap](https://filebrowserquantum.com/en/docs/help/roadmap/)). Versioning is an open request ([#2437](https://github.com/gtsteffaniak/filebrowser/issues/2437)). A delete in the web UI is final on the server, but a laptop with versioning on keeps its copy (Inference).
- **Security:** more than 60 advisories are published, eight of them on 2026-12-09 alone ([advisories](https://github.com/gtsteffaniak/filebrowser/security/advisories)). Many are about shares and access rules. That's a reason to keep it tailnet-only and updated.
- **Accounts and Syncthing:** Syncthing has no accounts. Give each User one folder (`files/<user>/`), share it only with that User's laptop, and set it as their FileBrowser scope. Whoever administers the Syncthing GUI sees every folder.
- **Kavita:** browsing changes nothing. Saving or overwriting writes *into* the file (Inference, from the in-place write). **Mount the media folders read-only.**
- **Resources:** the docs list 50–300 MB of memory for indexing, depending on size. Not measured here.

## Sync-in + Syncthing + Euro-Office

[Sync-in](https://github.com/Sync-in/server) is an AGPL file platform with its own desktop client. Its changelog starts at v1.1.0 (2025-07-19). In the past year one developer made nearly all the commits (775 of about 865, git log). Code claims are from the 2026-12-12 commit.

**For it:**
- Files stay ordinary files. An admin can attach an existing server folder to a space "without importing it" ([foundations](https://sync-in.com/docs/architecture/foundations)). The folder needs read and write access for the server's user ([spaces and shares](https://sync-in.com/docs/admin-guide/spaces_shares)), which `PUID`/`PGID` set ([compose](https://github.com/Sync-in/server/blob/main/docker/docker-compose.yaml)).
- **Euro-Office is supported by name**, with a [compose file](https://github.com/Sync-in/server/blob/main/docker/config/eurooffice/docker-compose.eurooffice.yaml).
- The session key comes from the file's size and time and is stored in the cache database for up to 4 hours, so it goes stale less easily than FileBrowser's and survives a restart ([manager code](https://github.com/Sync-in/server/blob/main/backend/src/applications/files/editors/only-office/only-office-manager.service.ts)). Inference, same code: the key has no path in it, so a file and its exact copy would share one editing session if both are open.
- Editors, web, WebDAV and sync share one locking system ([foundations](https://sync-in.com/docs/architecture/foundations)). Syncthing writes to the disk directly, so it doesn't see those locks.

**Against it:**
- **A save doesn't check for outside changes either** (`saveDocument` in the same file). Versioning is planned, with no date ([#156](https://github.com/Sync-in/server/issues/156)).
- **Its own sync client is weaker than Syncthing.** In two-way mode the most recent file replaces the other by default, with no conflict copy ([sync guide](https://sync-in.com/docs/user-guide/sync), [`diff.ts`](https://github.com/Sync-in/desktop/blob/main/core/components/handlers/diff.ts)). It syncs on a schedule; syncing on change is an open request ([#44](https://github.com/Sync-in/desktop/issues/44)). So Syncthing stays the sync half.
- **Addresses:** the editor containers must reach Sync-in's public URL, and an external document server must be reachable from both the browser and Sync-in ([proxy docs](https://sync-in.com/docs/setup-guide/proxy)). Here that means containers calling Caddy on the host, which ufw blocks by default. It needs a pinned subnet, one ufw rule and a Caddy route for Euro-Office (Inference). That is the kind of wiring behind several past incidents.
- It needs MariaDB, and at least 1 GB of RAM ([Docker docs](https://sync-in.com/docs/setup-guide/docker)).

## OpenCloud + Euro-Office

[OpenCloud](https://github.com/opencloud-eu/opencloud) needs no database and has releases about every six months on its production line ([lifecycle](https://docs.opencloud.eu/docs/admin/resources/lifecycle)). It keeps all versions by default ([FAQ](https://docs.opencloud.eu/docs/admin/resources/faq)), and its desktop client makes "conflicted copy" files ([conflicts](https://docs.opencloud.eu/docs/user/desktop-client/common-functionality/conflict-files)). As a home for *only* the Users' own documents, it's the most complete replacement.

**Why the existing HDD folders don't fit:**
- **There's no External storage.** It's an open request since 2025-05 ([#894](https://github.com/opencloud-eu/opencloud/issues/894)). A maintainer described a second storage provider as a way to do it, and called it "not polished" ([#1756](https://github.com/opencloud-eu/opencloud/issues/1756)).
- **Bind mounts break a documented rule.** Everything under `storage/users` must be on one filesystem, because OpenCloud relies on renames ([PosixFS](https://docs.opencloud.eu/docs/admin/configuration/storage/storage-posix)). Linux refuses a rename between two mount points even on the same disk ([rename(2)](https://man7.org/linux/man-pages/man2/rename.2.html)). So the folders would have to move into OpenCloud's tree, and every other service's mounts with them.
- **Collaborative mode** (other programs writing too) is for "well-defined use cases", and needs "significantly more system resources" (same page). Folder sizes have come out wrong after large imports ([#3109](https://github.com/opencloud-eu/opencloud/issues/3109), open).
- **Cost of taking in terabytes:** it reads every new file in full for checksums ([`assimilation.go`](https://github.com/opencloud-eu/reva/blob/main/pkg/storage/fs/posix/tree/assimilation.go#L793)). About 1.75 TB at 100 MB/s is some five hours of reading (estimate).
- **Hardlinks:** it stores each file's ID, name and parent as extended attributes. Hardlinks share those, so two names in one space would each look like a clash and be re-tagged (Inference, from the "ID clash" branch of that file). The content isn't touched. No source was found that discusses it.

**Euro-Office:** the docs call the setup a community contribution, "not officially supported", and say Euro-Office is "in its early stages and may have stability issues" ([docs source](https://github.com/opencloud-eu/docs/blob/main/docs/admin/configuration/office-and-editing/euro-office.md)). It connects over WOPI, so the running container would need `WOPI_ENABLED=true`. Each side has one address, so the ufw point above applies here too ([compose](https://github.com/opencloud-eu/opencloud-compose/blob/main/weboffice/euro-office.yml)). In a phone browser, Euro-Office's community edition only offers the mobile view for reading over WOPI ([README](https://github.com/opencloud-eu/opencloud/blob/main/services/collaboration/README.md)).

## Staying on Nextcloud, slimmed down

- **The server was in bad shape until yesterday.** Background jobs hadn't run since August, and it wrote a 23 GB debug log ([incident](../incidents/2026-12-12-nextcloud-background-jobs-not-running.md)). File locks were in the database, and are now in Redis. The service page says those fixes don't touch the UI's weight. The user sees no difference since (2026-12-13).
- **What's left to try:** disable apps nobody uses (Calendar, Contacts and similar). The official guide adds OPcache settings and moving previews to Imaginary ([server tuning](https://docs.nextcloud.com/server/latest/admin_manual/installation/server_tuning.html)). How much each helps here is unknown.
- **What stays:** the uid 33 permissions on the HDD folders, one-major-at-a-time upgrades and the MariaDB upgrade (follow-up 114).
- Its Euro-Office connector also stores a random key per file and deletes it on Nextcloud's own file events ([`FileUtility.php`](https://github.com/Euro-Office/eurooffice-nextcloud/blob/main/lib/FileUtility.php)), so outside changes may be a weak spot there too (Inference).

## Where the 5 seconds go (not found)

Measured by the user on 2026-12-13, with Firefox 162 on a Windows laptop at `https://drive.example.com`:

- **The server answers fast.** `/login` took about 0.02 s on `localhost:8080` (0.10 s for the first request) and 0.03 s through Caddy. Load average was 0.3, and the Wi-Fi link was at 1200.9 Mbit/s both ways.
- **So does the network.** From the laptop, `/login` took 0.06–0.17 s, and ping averaged 9 ms.
- **With Firefox's cache disabled** (about 180 requests, 3.8 MB transferred), the first four loads took 6.5, 5.2, 5.8 and 5.9 s. The next nine took 1.2–2.7 s. What ended the slow spell isn't known.
- **HTTP/3 is ruled out.** In the later runs, four loads with it off averaged 2.3 s, and four with it on averaged 1.7 s.
- Firefox keeps its cache when it closes, so the everyday first load should be lighter than these.

**The 4 TB USB disk waking from sleep was the main suspect**, because the Files page lists the External storage folders. **Test B (2026-12-13) found no sign of it.** After more than an hour without Nextcloud, the user opened it normally at 12:20:10, then hard-reloaded it at 12:21:10, while homelab checked the disk every second from 12:19:48 to 12:21:20:
- The disk was awake at every check, and no check took longer than 129 ms (59 ms around the first load).
- Something was already reading it about 9 times a second, and neither load changed that. What reads it wasn't checked. While that goes on, the disk is unlikely to fall asleep.

The load times and the slowest requests weren't noted, so the test doesn't show where the time goes, or whether that first load was slow. Output: `~/nextcloud-testb-1.txt` on homelab.

**Stopped by the user on 2026-12-13**, who will live with the slow loads for now. To pick it up again: after an hour without Nextcloud, open it once with the cache on and Firefox's Network tab open, and note the load time and the 5 slowest requests with their Blocked and Waiting times. The disk check isn't needed again. What feels slow in general use hasn't been described either.

## Ruled out

- **Seafile 13:** stores files as blocks, not whole files, and its folder view is read-only ([seaf-fuse](https://manual.seafile.com/latest/extension/fuse/)). The HDD folders couldn't stay in place. It also needs MySQL and Redis.
- **ownCloud Infinite Scale:** OpenCloud's sibling. Its docs say the PosixFS driver has no versioning yet ([source](https://github.com/owncloud/docs-ocis/blob/master/modules/admin/pages/deployment/storage/posixfs.adoc)), so it offers less than OpenCloud here.
- **Pydio Cells:** its ONLYOFFICE plugin is documented for the Enterprise edition ([docs](https://docs.pydio.com/latest/admin-guide/quick-start/add-collaboration-tools/ent-only-office/)).
- **SFTPGo:** document editing is Enterprise only ([README](https://github.com/drakkan/sftpgo#sftpgo-enterprise)).
- **Cloudreve 4:** supports ONLYOFFICE over WOPI, but tracks files as blobs in its database ([concepts](https://docs.cloudreve.org/en/usage/concept)). Outside edits wouldn't fit that (Inference).
- **Filestash:** its ONLYOFFICE plugin makes a separate key per user, so two people wouldn't share a session, and it only writes the file on an explicit save, not on close ([code](https://github.com/mickael-kerjean/filestash/blob/master/server/plugin/plg_editor_onlyoffice/index.go)).
- **copyparty:** edits Office files only with Collabora, and says there's no documentation for it yet ([README](https://github.com/9001/copyparty#wopi-server)).
- **Collabora instead of Euro-Office:** its rendering process died on every open on this host, never explained ([Collabora](../services/collabora.md)). Worth a retry only if Euro-Office fails.
- **CryptPad:** keeps files encrypted in its own drive, which Syncthing can't sync ([October round](../services/nextcloud.md#why-this-one)). That reason doesn't depend on iOS.
- **Syncthing + desktop LibreOffice only:** no web UI and no in-browser editing, both needed.

## Running both during a trial

**One Euro-Office should be able to serve Nextcloud and the new app at once** (Inference). Each app sends its own file and callback addresses with every document, and only the JWT secret is shared. FileBrowser and Sync-in use the same API as Nextcloud, so the container needs no change. No source was found that confirms two apps on one Euro-Office. All apps would share the one `<JWT_SECRET>`, which the [setup notes](../services/euro-office.md#container) place in Euro-Office's compose file (unverified).

**Migration** is a copy. The Users' files are plain files in `~/docker/nextcloud/data/data/<user>/files/`. They're copied to a new root owned by uid 1000, and the HDD folders don't move. Versions, trash and share links don't carry over. On the Surface, the Syncthing folder needs a **new path**: never sync one folder with both clients.

**Rollback** during the trial is removing one container, since Nextcloud keeps its own copy. After the cut-over, only files changed since then need copying back. Keep the stopped Nextcloud stack and its database until a set date.

**If Nextcloud goes,** the public Funnel on `:10000` can close. Euro-Office's `:8443` could become a Caddy route on the tailnet, which would change [ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md).

## Trial plan

**Gate 0, no install:** answered on 2026-12-13: Nextcloud still feels slow after the 2026-12-12 fixes, so the trial goes ahead. Where the 5-second first load goes (server, network or browser) wasn't found, and the user stopped looking that day ([measurements](#where-the-5-seconds-go-not-found)). If it's the network or the browser, a new app could be slow too.

1. **Web half.** Start FileBrowser Quantum, pinned to a stable version tag, as uid 1000, with a Caddy route and the `office` network. Give it one new test folder read-write, and the media folders **read-only** and unindexed. Nextcloud is untouched.
2. **Office.** Connect Euro-Office and use copies of real documents.
3. **Sync half.** Share the test folder with the Surface, with staggered versioning on **both** ends.
4. **Two weeks of real use** on a copy of Documents, with Nextcloud still holding the originals.

| Gate | Pass | Fail |
|---|---|---|
| Feel | The User finds it clearly lighter than Nextcloud, on the laptop | No real difference: stay |
| Save | docx, xlsx and pptx save from the browser and open on the laptop, 10 out of 10 | Any lost save that can't be explained |
| Long session | Still saves after 3 hours open, with the token lifetime raised | Silent failure |
| Outside change | Closed document, edited on the laptop: the browser opens the new content | Old content shows |
| Overlap | Open in the browser, edited on the laptop, saved in the browser: the laptop's text is in `.stversions` | It's nowhere |
| Two Users | Two accounts edit one document together, and can't see each other's folders | Either fails |
| Nextcloud | Documents still open and save in Nextcloud all along | Any breakage |
| Backup night | Nothing lost when documents were closed first; note what an open tab does | Loss with everything closed |

If only **Save**, **Outside change** or **Long session** fails, repeat steps 1–2 with Sync-in. If both fail, stay on Nextcloud.

## Host checks needed first

All read-only:
- How big each User's `files/` folder is, and free space on the NVMe. The new root goes under `~/docker` (in the nightly backup already) or on the HDD (restic's list must then be extended).
- Which Nextcloud apps are enabled, and whether any share links are still in use.
- Memory and response time of the Nextcloud containers (`docker stats`, a timed page load), as the baseline.
- Euro-Office's version and compose file, which the Playbook has never verified, and which containers are on the `office` network.
- Any files under the Users' folders that aren't readable, or have names Windows can't hold.

## Unverified

- FileBrowser Quantum with Euro-Office on this host, including saves through the internal addresses.
- Every point marked Inference, above all the long-session, restart and outside-change behaviour.
- Whether Nextcloud keeps versions and trash on External storage here. If it doesn't, less is lost by leaving.
- Editing in iPhone Safari with any of these. That's information only, since nobody asked for it.
- Any measured speed difference. No benchmark was found or run.

## Brief

From the user, 2026-12-13, with the October needs carried over:

1. **What changed?** iOS app support is no longer needed.
2. **Needed:** in-browser editing of Office documents, file sync, a web UI, several Users.
3. **Not needed:** share links for outsiders, Calendar, Contacts.
4. **Shape:** "a combination of an office suite service + a file syncing service", so separate services are fine.
5. **Complaints:** Nextcloud feels heavy to use; then the recurring server-side incidents.

**Confirmed by the user, 2026-12-13:**
- The HDD folders (`media/manga`, `media/lns`, `backup/vns`, `media/games`) stay browsable where they are. This is what puts FileBrowser Quantum ahead of OpenCloud.
- Reusing the Euro-Office container is preferred to a second office server.
- Tailnet-only access is enough.
- Editing in a phone browser is information only, not a criterion.
- Losing per-file versions and trash in the web UI is acceptable, with Syncthing's versions and restic behind it.
