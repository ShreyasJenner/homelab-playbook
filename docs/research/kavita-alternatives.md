# Research: Kavita with automatic AniList scrobbling, or an alternative

```
Question:   What gives everything Kavita does today plus automatic, per-User AniList (MAL…)
            scrobbling that works from the iPhone, with light novels going to AniList's Novel
            entry? Stay on Kavita, add something to it, or switch?
Researched: 2026-10-30, 2026-11-26, from GitHub repos, source code, releases and the GitHub API,
            official docs and wikis, AniList's API docs and live GraphQL queries, the App Store
            (iTunes lookup API and store pages) and AltStore sources. No host access.
Fits:       Kavita on homelab (Docker, tailnet-only behind Caddy)
```

The current setup is on the [Kavita service page](../services/kavita.md): Kavita 0.9.1.4 (`jvmilazz0/kavita:latest`) with four libraries. `/manga` and `/lns` are type Manga: volumes and chapters as CBZ, with ComicInfo.xml in the packed ones, and light novels are CBZ too. `/books` (classics) and `/wns` (web novels split into volume EPUBs) are type Book. There's one folder per Series, and Folder Watching is on. Reading profiles are bound per Series: Webtoon, a two-page right-to-left profile, and the LN book-reader profile on the iPhone. On the iPhone, people read in the Kavita PWA in Safari and in Komic (free tier). Every User has their own account. Kavita's AniList/MAL scrobbling is part of Kavita+, a paid add-on, and nothing says it was ever bought. [Authentik is retired](../services/authentik.md), so no IdP is running. Exposure stays tailnet-only ([ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md)).

Numbers that change over time are dated. Repo figures come from the GitHub API, and "open" is `open_issues_count`, which counts issues and PRs together. App Store figures come from `itunes.apple.com/lookup` and the US store pages. All of them are from **2026-11-26** unless marked "as of 2026-10-30". Nothing here was tried on the host.

## Summary

**Decision (user, 2026-11-26): stay on Kavita as it is, with no scrobbling for now, and watch BookOrbit.** The sidecar below scored best among the options that keep Kavita, but it was rejected: the user won't run it. BookOrbit's request for AniList sync, [bookorbit/bookorbit#2335](https://github.com/bookorbit/bookorbit/issues/2335) ("[Feature] Anilist Account / Sync"), was opened 2026-11-24. On 2026-11-26 it was a user's feature request: labelled `needs-triage`, with no assignee, milestone or linked PR, and 0 comments. If it ships and passes the gate below, the plan is to migrate to BookOrbit. Before that, BookOrbit's other must-haves get a fresh research round: the per-Series reading mode, new-file pickup with hardlinks, the iOS app's reader modes, and what migrating would cost. kmrs stays the runner-up. **Revisit both #2335 and kmrs in 2027-03.**

**The gate for BookOrbit's sync** is the brief's scrobbling must-haves:
- each User links their own AniList account
- progress and status are pushed automatically
- reads in the iOS app count
- light novels go to AniList's Novel entry

A Hardcover-style sync that only handles manga fails it.

The ranking below is the research result that the decision was made from.

1. **Top pick on the weights (rejected by the user, 2026-11-26): stay on Kavita and add [kavita-anilist-sync](https://github.com/Jefik/kavita-anilist-sync), a free sidecar.** It listens to Kavita's live progress events, so a read on any client that saves progress to Kavita gets pushed: the PWA, Klibri, Komic+, KOReader. Each User connects their own AniList account from a panel inside Kavita. It pushes volume progress, or chapter progress for Series without volumes, and moves the status to CURRENT or COMPLETED ([README](https://github.com/Jefik/kavita-anilist-sync#rules), [`progress.py`](https://github.com/Jefik/kavita-anilist-sync/blob/main/kavita_anilist_sync/progress.py)). A Series is linked by an `anilist.co/manga/<id>` web link, or by a link the User sets in the panel. AniList's Novel entries use that same URL form, so a light novel can point at its Novel ID, and no library has to change. **The risk is the project's age:** created 2026-11-02, last push 2026-11-04, 0 stars, one author. If it breaks, nothing has to migrate: it only reads from Kavita.
2. **Runner-up, and the only switch worth making: [KMServer (kmrs)](https://github.com/kmworks/kmrs) with the [KMReader](https://apps.apple.com/us/app/id6755198424) app.** kmrs is a Rust drop-in for Komga, and it has built-in per-User trackers for AniList, MAL, MangaBaka and Bangumi. "Completing a book triggers an update for that user's linked series" ([trackers](https://kmworks.date/server/enhancements/trackers/)). Its AniList search includes Novel entries ([`anilist.rs`](https://github.com/kmworks/kmrs/blob/main/crates/komga-server/src/service/tracker/providers/anilist.rs)). KMReader is a free, native App Store client for it. This option scores highest on the weights (8.40 against 7.95). It still isn't recommended: the server is two months old with one main developer, every User's progress and reading profiles would be lost, and it has no CB7 and no minute-level folder watching.
3. **Paid fallback: Kavita+ at $4/month** (the first month is $2 with `FIRSTTIME`; [kavitareader.com](https://www.kavitareader.com/), 2026-11-26). It scrobbles server-side for every User to AniList, MAL, MangaBaka and Hardcover, automatically every hour. **Light novels only scrobble as light novels in a library of type Light Novel.** CBZ in a Manga-type library is sent as Manga ([`PlusMediaFormatExtensions.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Models/Extensions/PlusMediaFormatExtensions.cs)), and Book-type libraries scrobble to Hardcover only. So `/lns` would have to change type, and Kavita warns that a type change "may lead to series being re-created and hence you may lose progress". Take this if the sidecar fails its trial.
4. **App-side tracking** (Aidoku as a sideloaded IPA, Tachimanga, Mangura) meets the must-haves only for reads inside that app. It never covers the browser. Aidoku's trackers are free, but the official app is an IPA or TestFlight build only. The App Store "Aidoku" is from another seller and has paid memberships.
5. **Verdict: stay on Kavita.** No alternative clearly wins once migration is counted, and options that keep Kavita win ties. Before any switch, push the current progress to AniList with the sidecar's **Past reading** (or Kavita+'s Backfill). AniList then holds a copy that apps such as Aidoku can pull back ([Migration](#migration)).

**Surprises this round:** Kavita has a hidden "Light Novel" library type that is the only way Kavita+ sends LNs to AniList's Novel entry. Komic's free tier doesn't sync progress back to Kavita, so reads in it can't be scrobbled by anything on the server. Suwayomi's AniList search leaves Novel entries out on purpose. And a Komga-compatible server with real trackers (kmrs) appeared in September 2026.

## Comparison

Only options that pass the must-haves are scored. Scores are 0–10 per criterion, weighted 35/25/20/15/5.

| | Kavita + kavita-anilist-sync | Kavita + Kavita+ | KMServer (kmrs) + KMReader | Kavita + Aidoku (IPA) | Kavita + Tachimanga / Mangura (paid) |
|---|---|---|---|---|---|
| **Where scrobbling lives** | Sidecar on the server (Kavita's events) | In the server | In the server | iPhone app | iPhone app |
| **Covers browser/PWA reads** | Yes | Yes | Yes | No | No |
| **Per User** | Yes, own AniList account each | Yes, own OAuth per provider | Yes, own accounts, and each User links their own Series | Yes (per phone) | Yes (per phone) |
| **Automatic** | On page events, plus a catch-up every 6 h | Every hour, not adjustable | On book completion | When a chapter is finished | When a chapter is finished |
| **LN → AniList Novel** | Yes, by link or ID; no library change | Only in a Light Novel-type library | Yes (search shows Novel entries) | Yes (search shows Novel entries) | Unverified |
| **Trackers** | AniList only | AniList, MAL, MangaBaka, Hardcover | AniList, MAL, MangaBaka, Bangumi | AniList, MAL, MangaBaka, Bangumi, Shikimori | Tachimanga: MAL, AniList, Bangumi, MangaUpdates, MangaBaka; Mangura: AniList, MAL |
| **Two-way / scores** | One-way; no scores | One-way progress; ratings and reviews pushed; Want to Read pulled | One-way; scores edited by hand | Can pull from the tracker | Pull on "Apply" (Tachimanga) |
| **Kavita parity** | Kavita unchanged | Kavita unchanged | Komga feature set ([below](#kmserver-kmrs--kmreader)) | Kavita unchanged; app ignores reading profiles (Unverified) | As Aidoku |
| **iPhone path** | PWA; Klibri (App Store, free) | Same | KMReader (App Store, free), kmweb PWA | Sideloaded IPA (SideStore) | App Store |
| **Cost** | Free | $4/month | Free | Free | Tachimanga $9.99/yr; Mangura Plus $12.99/yr (per User) |
| **Maintenance** | 3 weeks old, 0 stars | Kavita: 12,192 stars, 167 open | kmrs: 36 stars, 28 open, created 2026-09-18 | Aidoku: 4,807 stars, 160 open, beta | Closed source |
| **Score** | 7×.35 + 10×.25 + 7×.2 + 10×.15 + 2×.05 = **7.95** | 8×.35 + 10×.25 + 7×.2 + 4×.15 + 8×.05 = **7.70** | 9×.35 + 7×.25 + 9×.2 + 10×.15 + 4×.05 = **8.40** | 5×.35 + 9×.25 + 5×.2 + 10×.15 + 7×.05 = **6.85** | 5×.35 + 9×.25 + 6×.2 + 6×.15 + 6×.05 = **6.40** |

Why the scores are what they are:

- **Scrobbling:** server-side, automatic and per User is the ceiling. KMServer gets 9 because LNs map cleanly and it covers three more trackers. Kavita+ loses 2 for the library-type change LNs need. The sidecar loses 3 for AniList only and no MAL. The app-side options get 5 because browser reads never scrobble.
- **Parity:** KMServer gets 7 because it lacks CB7, Kavita's volume/chapter model, device-bound reading profiles and minute-level Folder Watching. The app options get 9, since reading profiles don't carry into a third-party app.
- **iPhone:** a native App Store app with EPUB scores 9. The PWA plus Klibri scores 7. A weekly-refreshed IPA without EPUB text scores 5.

**Tie rule.** KMServer leads the best stay-on-Kavita option by 0.45. Every User would lose their progress, and the server is two months old with one main developer. That isn't a clear win, so it counts as a tie, and the brief ranks options that keep Kavita higher on a tie.

**Failing a must-have, so not scored:** Komga (Java) on its own, and Komga with [komga-anilist-sync](https://github.com/johanderohan/komga-anilist-sync), which keeps one Komga login and one AniList token in `.env` and was last pushed 2026-02-21. Also Suwayomi, BookOrbit, Stump, Grimmory, Paperback, Komic and KMReader on plain Komga. Each one's reason is below.

## Kavita + kavita-anilist-sync (top pick, rejected)

Rejected by the user on 2026-11-26, and not adopted. It's kept here for reference.


- **What it is:** a Python service ([Jefik/kavita-anilist-sync](https://github.com/Jefik/kavita-anilist-sync)) with a panel that loads inside Kavita's web UI. "Updates each Kavita user's AniList list as soon as they finish a manga or light novel volume, without Kavita+." It "never changes Kavita's data" ([README](https://github.com/Jefik/kavita-anilist-sync#readme)).
- **How it gets progress:** one admin's connection to Kavita's SignalR hub receives `UserProgressUpdate` events for every user ([`kavita.py`](https://github.com/Jefik/kavita-anilist-sync/blob/main/kavita_anilist_sync/kavita.py), [`engine.py`](https://github.com/Jefik/kavita-anilist-sync/blob/main/kavita_anilist_sync/engine.py)). Kavita sends that event from `SaveReadingProgress` ([`ReaderService.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Services/Reading/ReaderService.cs)), the method behind `POST /api/reader/progress`, so any client that saves progress triggers it. A reconcile every 6 hours catches reads missed while it was disconnected. "An admin must have opened the panel once." Users stay in its database across restarts.
- **What it sends:** "A volume counts when its last page is opened." "Volume progress comes first. Chapter progress is only sent for series without volumes." It never lowers AniList progress, and it leaves COMPLETED and DROPPED entries alone. It sets CURRENT, then COMPLETED once a FINISHED title reaches its total. Only reads after setup are sent, unless the User runs **Past reading** ([README](https://github.com/Jefik/kavita-anilist-sync#rules)). It starts in **Dry run**, which only logs what it would send.
- **Light novels:** a Series matches through an `anilist.co/manga/<id>` link in its Kavita web links (the regex is in `kavita.py`), or through a link the User sets in the panel. AniList gives Novel and manga entries separate IDs under the same URL form. For *Kumo desu ga, Nani ka?*, `https://anilist.co/manga/86406` is the NOVEL and `86952` the MANGA (live AniList GraphQL query, 2026-11-26). So the `/lns` Series can point at Novel IDs whatever the library type. `/wns` web novels can be linked the same way where AniList has them. `/books` can be left out by not selecting it.
- **AniList login and Exposure:** the admin creates an AniList API client whose redirect URL is the one the panel shows (`<KAVITA_URL>/anilist-sync/callback`), and saves its ID (`<ANILIST_CLIENT_ID>`). Users connect through AniList's implicit grant (`response_type=token`; [`panel.js`](https://github.com/Jefik/kavita-anilist-sync/blob/main/kavita_anilist_sync/static/panel.js)). AniList accepts "any valid URI" as the redirect, and tokens "remain valid for 1 year", with no refresh tokens ([AniList auth docs](https://docs.anilist.co/guide/auth/)). The redirect happens in the User's browser, so a tailnet-only `https://manga.example.com` should work. That's an inference from the flow, not tested. Expect a reconnect each year.
- **Setup it needs:** a container, a Caddy route for `/anilist-sync/` on Kavita's host name, and `injector/kavita-anilist-sync.sh` run inside the Kavita container at every start. It adds a `<script>` tag to Kavita's `index.html` ([injector](https://github.com/Jefik/kavita-anilist-sync/blob/main/injector/kavita-anilist-sync.sh)). How to hook that into `jvmilazz0/kavita`'s start-up is Unverified. AniList tokens and Kavita keys are stored in its `data/sync.sqlite`, so that file counts as a secret.
- **iPhone:** the panel rides along in the PWA. Reads in the PWA, in [Klibri](https://apps.apple.com/us/app/id6768134637) ("Your reading progress goes back to your server, EPUB included"), or in Komic with Komic+ all reach Kavita, and so reach AniList. Free Komic doesn't sync progress ([Kavita wiki](https://wiki.kavitareader.com/guides/3rdparty/komic/)).
- **Gaps:** no MAL or other trackers, no scores, no two-way sync. Only `pages_read ≥ pages − 1` counts as finished.

## Kavita + Kavita+ (priced baseline)

- **Price:** "$2 first month" with FIRSTTIME, "Then $4/month afterwards" ([kavitareader.com](https://www.kavitareader.com/), 2026-11-26). It's "a monthly subscription for your individual instance and is node-locked" ([Kavita+ wiki](https://wiki.kavitareader.com/kavita+/)), so one subscription covers every User. The wiki mentions a yearly option, but no yearly price was found (Unverified). There's no lifetime licence ([FAQ](https://wiki.kavitareader.com/kavita+/faq/)).
- **What it unlocks:** external metadata (MangaBaka, Hardcover, ComicBookRoundup), scrobbling, recommendations, reviews and ratings, MAL stacks import, and no donate link ([Kavita+ wiki](https://wiki.kavitareader.com/kavita+/)). Since v0.9.1 it scrobbles "to AniList, MAL, Mangabaka, and Hardcover" and authenticates with OAuth ([v0.9.1 post](https://opencollective.com/kavita/updates/v0-9-1-kavita-overhaul-and-100k-installs), 2026-08-28).
- **Per User, automatic:** each User connects providers on their own Connections page. Tokens are stored per user (`AppUserScrobbleProvider`), and "Kavita scrobbles hourly", which can't be changed. A "Backfill Events" button builds events from past reading ([Progress Sync](https://wiki.kavitareader.com/kavita+/progress-sync/)). Every progress save queues a scrobble event, whatever the client (`ReaderService.SaveReadingProgress`, `ReaderController` mark-read endpoints, v0.9.1.4).
- **What it sends to AniList:** chapter read (chapter and volume numbers), want-to-read, score, review and read status ([`AniListScrobbleProviderService.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Services/Plus/ScrobbleService/AniListScrobbleProviderService.cs), [`ScrobbleV3Dto.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Models/DTOs/KavitaPlus/Scrobble/ScrobbleV3Dto.cs)). "Scrobbling Providers take the highest of existing + Kavita." Progress is never pulled back. Want to Read is synced *from* providers (`WantToReadSyncService`).
- **Which libraries scrobble where** (`ScrobbleProvidersForLibraryTypes` in [`KavitaPlusConfiguration.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.API/Services/Plus/KavitaPlusConfiguration.cs), v0.9.1.4): Manga goes to AniList, MangaBaka and MAL. **Light Novel** goes to AniList, Hardcover, MangaBaka and MAL. Book and Comic go to Hardcover only. So `/wns` and `/books` (type Book) never reach AniList.
- **How LNs are mapped:** the format sent is `LibraryType.Manga → seriesFormat is Epub ? LightNovel : Manga` and `LibraryType.LightNovel → LightNovel` ([`PlusMediaFormatExtensions.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Models/Extensions/PlusMediaFormatExtensions.cs)). **CBZ light novels in the Manga-type `/lns` go out as Manga**, and the match runs against manga entries. The event carries `series.AniListId`. A manual match accepts a pasted AniList URL (`ParseQueriedIds` in [`ExternalMetadataService.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Services/Plus/ExternalMetadataService.cs)), but the closed Kavita+ backend resolves it. Whether it keeps a Novel ID for a Manga-format Series is Unverified.
- **The Light Novel library type:** it's described as "Book library with special handling optimized for light novels" and "Allows Books to Scrobble with AniList for Kavita+" ([`LibraryType.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Models/Entities/Enums/LibraryType.cs)). It parses archives with the same manga regexes (`BasicParser` applies to every type but ComicVine and Image; `Parser.cs` maps LightNovel to `ParseMangaSeries/Volume/Chapter`). The reader is chosen by file format, so CBZ still opens in the manga reader ([`reader.service.ts`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/UI/Web/src/app/_services/reader.service.ts)). The UI ticks only EPUB by default for this type, so Archive would have to be ticked too. Whether the UI allows that is Unverified. Changing an existing library's type shows "may lead to series being re-created and hence you may lose progress and bookmarks" ([`en.json`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/UI/Web/src/assets/langs/en.json)). Back up `kavita.db` first.
- **OAuth and Exposure:** `/api/oauth/start` redirects the browser to Kavita+'s token relay, which sends it back to `<instance>/api/oauth/callback`. The instance URL is the Host Name setting or the request's host ([`OAuthController.cs`](https://github.com/Kareadita/Kavita/blob/v0.9.1.4/Kavita.Server/Controllers/OAuthController.cs)). If the redirect fails, you can paste the `apiKey` from the URL by hand ([Progress Sync](https://wiki.kavitareader.com/kavita+/progress-sync/)). So a tailnet-only URL should work, since it's a browser redirect (inference, not tested).
- **Won't scrobble when:** the Series isn't matched (it's then blacklisted until fixed in Matched Metadata), Don't Match is set, there's a scrobble hold, the library has scrobbling off, or there's no external ID ([Progress Sync](https://wiki.kavitareader.com/kavita+/progress-sync/)).

## KMServer (kmrs) + KMReader

- **What it is:** "A full-featured drop-in replacement for Komga in Rust — same library formats, API, and database". That means the same `/config` and `/data` mounts and `KOMGA_*` variables, plus OPDS v1.2/v2, Kobo and KOReader sync, a bundled React web UI (a PWA), and "reading trackers" ([README](https://github.com/kmworks/kmrs#readme)). The image is `ghcr.io/kmworks/kmrs`. v0.27.4 came out on 2026-11-15, with a release every few days. The repo was created 2026-09-18, has 36 stars and 28 open, is MIT-licensed, and 306 of its commits are from one author, who also wrote KMReader (GitHub API, 2026-11-26).
- **Trackers:** "per-user OAuth and reading-progress sync to AniList, MyAnimeList, Bangumi, and MangaBaka" ([enhancements](https://kmworks.date/server/enhancements)). "Each KMServer user connects their own platform accounts." Series are linked by hand on the Series page, one entry per provider. "Completing a book triggers an update for that user's linked series." It "never moves the platform value backward", and finishing the last chapter or volume "can complete the remote entry". Scores are edited by hand. "Synchronization is one-way: platform progress is not pulled back into KMServer." "The Java version has no tracker support" ([trackers](https://kmworks.date/server/enhancements/trackers/)).
  - It's driven by the event bus on `ReadProgressChanged … completed`, so any API client counts: the web UI, KMReader, Komic, Klibri, KOReader, Kobo ([`tracker_sync.rs`](https://github.com/kmworks/kmrs/blob/main/crates/komga-server/src/service/tracker_sync.rs)).
  - Auto mode chooses chapter or volume tracking from the book names (`v01` means volume), with a chapter offset ([`tracker.rs`](https://github.com/kmworks/kmrs/blob/main/crates/komga-core/src/tracker.rs)).
  - **LN → Novel:** the AniList search query has no `format_not_in`, and it maps `NOVEL` to `TrackMediaType::Novel` ([`anilist.rs`](https://github.com/kmworks/kmrs/blob/main/crates/komga-server/src/service/tracker/providers/anilist.rs)). So a CBZ light-novel Series can be linked to its Novel entry in any library.
  - **OAuth:** release and Docker builds embed kmworks' OAuth app credentials from CI secrets ([`docker-main.yml`](https://github.com/kmworks/kmrs/blob/main/.github/workflows/docker-main.yml)). The flow goes through a relay at `https://kmworks.date/oauth/<provider>/callback/` and back to `<instance>/api/v1/trackers/oauth/<provider>/callback` ([`oauth.rs`](https://github.com/kmworks/kmrs/blob/main/crates/komga-server/src/service/tracker/oauth.rs)). It's a browser redirect, so tailnet-only should work (inference). New logins depend on kmworks.date being up.
- **Parity with Kavita** (from Komga's docs; kmrs "scans the same library file types as Komga", [intro](https://kmworks.date/server/intro)):
  - Formats: CBZ/ZIP, CBR/RAR, PDF and EPUB, with **no 7z/CB7** ([Komga FAQ](https://komga.org/docs/faq), as of 2026-10-30).
  - Layout: "a Series for each subfolder of any library" ([Komga scan](https://komga.org/docs/guides/scan-analysis-refresh), as of 2026-10-30). The one-folder-per-Series layout works as it is, but there are no separate volume and chapter levels. Hardlinks are ordinary files, so no identity mount is needed.
  - New files: scheduled scans, hourly at the most often, plus a scan on startup. There's no directory watcher ([Komga libraries](https://komga.org/docs/guides/libraries)), and none was found in kmrs's tree. Turn off "Automatically convert to CBZ" and extension repair for the read-only, hardlinked folders.
  - Reader: the kmweb reader has double pages, Webtoon scroll and vertical turns. Reading direction comes from a per-Series override, then the Series metadata direction, then the global default ([`effectiveSettings.ts`](https://github.com/kmworks/kmrs/blob/main/webui/src/components/reader/effectiveSettings.ts), [`reader.json`](https://github.com/kmworks/kmrs/blob/main/webui/src/lib/i18n/locales/en/reader.json)). The Series metadata direction lives on the server and applies on every device. The page-layout override is held in the browser (Unverified where it's stored).
  - Also: multiple users, an OAuth2/OIDC login endpoint (`api/oauth2.rs`), OPDS, and Kobo and KOReader sync.
- **KMReader:** [App Store](https://apps.apple.com/us/app/id6755198424), 7.4 from 2026-11-15, iOS 17.0+. It's free; the only in-app purchases are tips ($0.99/month, $5.99/year). It has "LTR, RTL, vertical, Webtoon, spreads … per-book preferences", a native EPUB reader, offline downloads, and "On supported servers, manage AniList, MyAnimeList, Bangumi, and MangaBaka tracker accounts and series links" ([README](https://github.com/kmworks/kmreader#readme)). The trackers appear only against KMServer, not plain Komga ([kmworks.date/reader](https://kmworks.date/reader/)). Komga clients such as Komic, Klibri, Boundless and Aidoku also work with it.
- **Fallback:** kmrs "opens and upgrades existing komga data directories … and the Java version can still open libraries written by kmrs". If kmrs is abandoned, Komga (Java, [1.30.2](https://github.com/gotson/komga/releases), 2026-11-24, 5 open) can take over the data, minus the trackers.

## iPhone apps with trackers

| App | Distribution, version, date | Servers | Trackers | Automatic? Syncs to server? | LN/EPUB | Price |
|---|---|---|---|---|---|---|
| **Aidoku** (official) | IPA [v0.9-4](https://github.com/Aidoku/Aidoku/releases/tag/v0.9-4), 2026-10-16, min iOS 15.0 ([AltStore source](https://raw.githubusercontent.com/Aidoku/Aidoku/altstore/apps.json)); TestFlight via Discord. "AltStore PAL is not supported" ([README](https://github.com/Aidoku/Aidoku#installation)) | Kavita, Komga, Suwayomi built in | AniList, MAL, MangaBaka, Bangumi, Shikimori; Kavita/Komga/Suwayomi as "enhanced" trackers ([source tree](https://github.com/Aidoku/Aidoku/tree/main/Aidoku/Core/Tracking/Trackers)) | Yes: `setCompleted` on chapter finish ([`TrackerManager.swift`](https://github.com/Aidoku/Aidoku/blob/main/Aidoku/Core/Tracking/TrackerManager.swift)); page progress goes back to Kavita (`KavitaTracker: EnhancedTracker, PageTracker`) | AniList search includes NOVEL (`AniListQueries.swift`, `getMediaType`). Kavita pages come as images (`api/Reader/image`), so EPUB text isn't readable | Free |
| "Aidoku - Manga Reader" on the App Store | [1.0.8](https://apps.apple.com/us/app/id6822199630), 2026-11-24, iOS 16+, seller 文卓 杨 / "PPMAN" | Says Komga, Kavita, Suwayomi | Unverified | Unverified | CBZ/ZIP | Membership $0.99/month, $9.99/year. **Not by Aidoku's developer** (Skittyblock signs the CLA), so treat it as unofficial |
| **Tachimanga** | [App Store 5.4](https://apps.apple.com/us/app/id6447486175), 2026-11-12, iOS 15+ | Komga built in; Kavita and Suwayomi through extensions | MAL, AniList, Bangumi, MangaUpdates, MangaBaka; Komga, Kavita and Suwayomi "Enhanced" (beta) ([tracking guide](https://tachimanga.app/help/guides/tracking.html)) | "Reaching the last page of a chapter … uploads the new progress". Enhanced trackers merge automatically | ZIP/CBZ and EPUB; LN → Novel Unverified | Premium $1.99/month, $9.99/year, $24.99 or $29.99 lifetime. Which features are Premium is Unverified |
| **Mangura** | [App Store 1.3](https://apps.apple.com/us/app/id6798189519), 2026-11-13, **iOS 26.0+** | Komga, Kavita, Suwayomi | AniList, MAL, "send progress as you read" | Yes, with **Mangura Plus** ("Unlock … tracking") | CBZ/CBR/ZIP/EPUB import; LN → Novel Unverified | Plus $1.99/month, $12.99/year, $24.99 lifetime |
| **Boundless Reader** | [App Store 3.5.7](https://apps.apple.com/us/app/id6804857456), 2026-11-24, closed source ([repo](https://github.com/BoundlessReader/BoundlessReader)) | Komga only | AniList, MAL, Kitsu, MangaUpdates, MangaBaka, Shikimori, Bangumi | Unverified | Novels (CBZ, EPUB, text) | Free; no in-app purchases listed |
| **Paperback** | [App Store 0.8.11](https://apps.apple.com/us/app/id1626613373), last updated **2025-02-28**; IPA v0.8.11-r2, 2025-05-20 | Kavita (Kavya extension), Komga | Through extensions (Unverified which) | Chapter-level sync with Kavita (Kavita wiki, as of 2026-10-30) | Manga | Free |
| **Komic** | [App Store 1.36.0](https://apps.apple.com/us/app/id6744676973), 2026-11-16, iOS 17.5+ | Kavita, Komga | **None** listed | **Progress sync needs Komic+** | CBZ, CBR, PDF, EPUB | Komic+ $0.99/month, $8.99/year, $22.99 lifetime |
| **KMReader** | App Store 7.4, see above | Komga API (KMServer for trackers) | Through KMServer only | Through KMServer | DIVINA, EPUB, PDF | Free |

Apps with no trackers that read from Kavita and sync progress back to it: [Klibri](https://apps.apple.com/us/app/id6768134637) (2.1.1, 2026-11-20, iOS 16+, free; RTL, two-page, webtoon and an EPUB reader; whether it has a per-Series mode is Unverified), Sutra, Suwatte and ComBook (TestFlight, closed source, Pro tier). With the sidecar or Kavita+ on the server, reads in any of them get scrobbled.

**SideStore fit:** only Aidoku needs sideloading. It takes one of the three active-app slots, SideStore included, and must be refreshed every 7 days. Its AltStore-format source can be added to SideStore. Whether it runs on iOS 27.2.1 is Unverified: no maximum iOS version is stated, and SideStore's release notes didn't say.

## Re-checked, no AniList scrobbling

- **Komga** (Java): nothing about AniList or scrobbling in its [CHANGELOG](https://github.com/gotson/komga/blob/master/CHANGELOG.md), only "better handling of tachiyomi tracking" in 0.95.2 (2021-05-14). Its formats, readers and layout match kmrs above. Third-party Komga syncs: [komga-anilist-sync](https://github.com/johanderohan/komga-anilist-sync) is single-user (one `KOMGA_USERNAME` and one AniList token), chapter-based and needs an `anilist` link on each Series. It was created and last pushed 2026-02-21. [komga-sync](https://github.com/lmaonator/komga-sync) is a userscript last pushed 2024-01-29.
- **BookOrbit** (v3.10.0, 2026-11-24): "automatic sync out to Hardcover, Readwise, and StoryGraph" only ([README](https://github.com/bookorbit/bookorbit#readme)). Its first-party iOS app needs iOS 26+ (as of 2026-10-30).
- **Stump** (v0.1.14, 2026-11-18): AniList appears only as a metadata provider (`crates/integrations/metadata/src/providers/anilist.rs`). The iOS app is still a paid TestFlight beta ([mobile docs](https://github.com/stumpapp/stump/blob/main/docs/content/docs/apps/mobile/index.mdx)). As of 2026-10-30, vertical scroll in the app was "Currently disabled".
- **Grimmory** (v3.5.1, 2026-11-20): Hardcover sync only (`HardcoverSyncService.java`).
- **Suwayomi-Server** (v2.4.2373, 2026-11-21) fails four must-haves:
  - EPUB pages are pulled out as images (`EpubPageLoader.getImagesFromPages`), so there's no text reader for `/books` and `/wns`.
  - "If you add more chapters then you'll have to manually refresh the chapter list" ([Local Source](https://github.com/Suwayomi/Suwayomi-Server/wiki/Local-Source)), and the local source copies ComicInfo.xml into the Series folder (`LocalSource.kt`).
  - Per-user accounts and per-user tracker tokens exist only on `master`, merged 2026-09-30 ([Multi-User](https://github.com/Suwayomi/Suwayomi-Server/blob/master/docs/Multi-User-Authentication.md)), not in the stable release.
  - AniList search uses `format_not_in: [NOVEL]`, and only chapter progress is pushed ([`AnilistApi.kt`](https://github.com/Suwayomi/Suwayomi-Server/blob/master/server/src/main/kotlin/suwayomi/tachidesk/manga/impl/track/tracker/anilist/AnilistApi.kt)).

## Formats, readers and layout (carried over)

As of 2026-10-30 unless dated:

- **Kavita** reads "cbr, cbz, zip/rar/rar5, 7zip, raw images" and "epub, pdf" ([README](https://github.com/Kareadita/Kavita#what-kavita-provides)). The manga reader has LTR/RTL, vertical, "Infinite Scroll/Webtoon mode", and Single, Double and "Double (Manga)" layouts ([reader](https://wiki.kavitareader.com/guides/readers/comic-manga/)). The EPUB reader has scroll and 1/2-column layouts and vertical writing ([EPUB reader](https://wiki.kavitareader.com/guides/readers/epub/)). There's OPDS 1 + PSE, KOReader sync, and OIDC since v0.8.8. Series must each sit in their own folder ([Scanner](https://wiki.kavitareader.com/guides/scanner/)). Still v0.9.1.4 (2026-09-02), with the last push 2026-11-25 and 167 open (2026-11-26).
- **Komga / kmrs** read CBZ, ZIP, CBR, RAR, PDF and EPUB, but not 7z. The web reader has LTR, RTL, Vertical and Webtoon, follows the reading-direction metadata, and does double pages ([DIVINA webreader](https://komga.org/docs/guides/webreader-divina)). There's OPDS 1.2 + PSE and OPDS 2, and Kobo and KOReader sync. Grouping is Series → books.
- **BookOrbit, Stump, Grimmory:** CBZ/CBR (plus CB7 for BookOrbit and Grimmory), EPUB and PDF, each with an RTL, long-strip and two-page reader. Stump's mobile app had no vertical scroll. All of them read the one-folder-per-Series layout (BookOrbit through its "Series folders" option; Grimmory groups by metadata, Unverified for files without tags).

## Migration

- **Nothing imports Kavita progress** (2026-10-30, re-checked 2026-11-26). BookOrbit's wizard has no Kavita source ([Migration](https://bookorbit.app/migration/)). A GitHub search on 2026-11-26 for "kavita komga progress", "kavita to komga" and "kavita export progress" found only the reverse tool, [morsok/ko2ka](https://github.com/morsok/ko2ka) (Komga → Kavita), last pushed 2026-05-03.
- **Pulling progress back from AniList:** KMServer can't ("platform progress is not pulled back"). Kavita+ pulls only Want to Read. Aidoku can pull from a tracker into the app (`syncProgressFromTracker`, the `autoSyncFromTracker` setting) and then push page progress to a Komga or Kavita server through its enhanced tracker. Tachimanga shows an "Apply" button when the remote progress is ahead, and its enhanced trackers merge into the server.
- **A cheaper switch, if one is ever made:** (1) on Kavita, run the sidecar's Past reading (or Kavita+'s Backfill) so AniList holds every User's progress; (2) on the new server, each User links their Series to the same AniList entries; (3) each User opens their Series in Aidoku with "sync from tracker", which marks chapters read and writes them to the server. The whole chain is Unverified. It would only be as good as chapter and volume numbers match on both sides.
- **The practical path is the same as before:** point the new server at the same folders, read-only, and run it beside Kavita until it's trusted. iOS apps need HTTPS, which [Caddy](../services/caddy.md) already gives on the tailnet.

## Dropped

- **Codex:** no EPUB, so it can't hold `/books`, `/wns` or EPUB light novels.
- **Calibre-Web / Calibre-Web-Automated:** need a Calibre library, and CWA's ingest removes the source files.
- **Audiobookshelf:** one item per folder, so a Series folder of volumes becomes one book.
- **Ubooquity:** closed source, last release 3.1.0 (2025-08-10), thin docs.
- **Mango:** archived; last release 2022.
- **LANraragi:** an archive manager with "barebones" EPUB and no Series → Volume → Chapter model.
- **BookLore:** in maintenance mode, superseded by BookOrbit (as of 2026-10-30).
- **COPS:** needs a Calibre library (as of 2026-10-30).
- **Uchiyomi** ([AngeloSha/uchiyomi](https://github.com/AngeloSha/uchiyomi), new): its own table says ❌ for "Reads text ebooks (reflowable EPUB)".
- **BookOasis** ([leeyj/BookOasis_stable](https://github.com/leeyj/BookOasis_stable)): no tracker integration in its README.
- **Mocha** ([johagan94/mocha-server](https://github.com/johagan94/mocha-server)): has AniList/MAL scrobbling, but its README names no EPUB reader, it has 0 stars, and it's a downloader-first design.
- **Kaviyy:** an Android client, not iOS.

## Sources

Retrieved 2026-11-26 unless the text gives another date.

- Kavita v0.9.1.4 source on GitHub (tag `v0.9.1.4`):
  - `Kavita.API/Services/Plus/KavitaPlusConfiguration.cs`, `Kavita.Models/Extensions/PlusMediaFormatExtensions.cs`, `Kavita.Models/Entities/Enums/LibraryType.cs`
  - `Kavita.Services/Plus/ScrobbleService/*.cs`, `Kavita.Services/Plus/ExternalMetadataService.cs`, `Kavita.Services/Reading/ReaderService.cs`
  - `Kavita.Server/Controllers/{OAuthController,ReaderController,LibraryController}.cs`
  - `UI/Web/src/app/sidenav/_modals/library-settings-modal/*`, `UI/Web/src/app/_services/reader.service.ts`, `UI/Web/src/assets/langs/en.json`
- Kavita wiki ([Kavita+](https://wiki.kavitareader.com/kavita+/), [Progress Sync](https://wiki.kavitareader.com/kavita+/progress-sync/), [FAQ](https://wiki.kavitareader.com/kavita+/faq/), [License Management](https://wiki.kavitareader.com/kavita+/license-management/), [Komic](https://wiki.kavitareader.com/guides/3rdparty/komic/)), [kavitareader.com](https://www.kavitareader.com/), [v0.9.1 post](https://opencollective.com/kavita/updates/v0-9-1-kavita-overhaul-and-100k-installs)
- kavita-anilist-sync: README, `kavita_anilist_sync/{engine,kavita,anilist,progress}.py`, `static/panel.js`, `injector/kavita-anilist-sync.sh` (`main`, 2026-11-04)
- AniList: [auth docs](https://docs.anilist.co/guide/auth/), [implicit grant](https://docs.anilist.co/guide/auth/implicit), live GraphQL query at `graphql.anilist.co`
- kmrs: [README](https://github.com/kmworks/kmrs#readme), [kmworks.date/server](https://kmworks.date/server/intro) (intro, enhancements, trackers, limitations), source (`crates/komga-core/src/tracker.rs`, `crates/komga-server/src/service/{tracker_sync.rs,tracker/oauth.rs,tracker/providers/anilist.rs}`, `webui/src/components/reader/effectiveSettings.ts`, `.github/workflows/*.yml`); [KMReader README](https://github.com/kmworks/kmreader#readme), [kmworks.date/reader](https://kmworks.date/reader/)
- Komga: [CHANGELOG](https://github.com/gotson/komga/blob/master/CHANGELOG.md), [libraries](https://komga.org/docs/guides/libraries); komga-anilist-sync and komga-sync READMEs
- Suwayomi-Server: README, wiki Local-Source, `docs/Multi-User-Authentication.md`, `AnilistApi.kt`, `LocalSource.kt`, `EpubPageLoader.kt`, `TrackerPreferences.kt`; releases API
- Aidoku: README, AltStore source `apps.json`, release v0.9-4, source (`Core/Tracking/**`, `Core/Sources/BuiltIn/Kavita/KavitaSource.swift`, `Features/Reader/ReaderSettingsView.swift`)
- Tachimanga: [home](https://tachimanga.app/), [tracking](https://tachimanga.app/help/guides/tracking.html), [premium](https://tachimanga.app/help/guides/premium.html)
- App Store: `itunes.apple.com/lookup` and `/search` (US), and `apps.apple.com/us/app/id…` pages for in-app purchase prices (Komic, KMReader, Tachimanga, Mangura, Sutra, the App Store "Aidoku"); Paperback [site](https://paperback.moe/) and releases
- BookOrbit, Stump, Grimmory: READMEs and repo trees; Stump mobile docs
- GitHub REST API: `repos/…`, `…/releases`, `…/git/trees/…`, `…/contributors`, `search/repositories` (kavita/komga with anilist, myanimelist, scrobble, tracker, progress)
- Carried from 2026-10-30: the sources listed in that round (Kavita, Komga, BookOrbit, BookLore, Grimmory, Codex, Stump, Calibre-Web, CWA, Audiobookshelf, Ubooquity docs and repos)

## Brief

The 2026-10-30 round compared alternatives to Kavita by iOS app, UI, EPUB/PDF reading, maintenance, images, auth, Kavita migration and comics support.

Round 2026-11-26, decided with the user:

1. **What's needed?** Everything Kavita does, plus automatic AniList (MAL etc.) scrobbling, per User, that works from the iPhone.
2. **What are the dealbreakers?**
   - CBZ manga and EPUB books in one server.
   - RTL, webtoon and double-page modes, and a per-Series reading mode.
   - Reads the one-folder-per-Series layout as it is, and picks up new files automatically.
   - Multiple user accounts.
   - AniList scrobbling, with each User linking their own AniList account.
   - Automatic one-way progress (chapter/volume) and status updates.
   - Manga and light novels both scrobble, and light novels go to AniList's **Novel** entry, not the manga entry of the same title. Check how each candidate maps this, including when LNs are CBZ in a Manga-type library.
3. **What are the bonuses?** MAL, then other trackers (MangaUpdates, Kitsu, MangaBaka…). Web-novel scrobbling (classics excluded). Two-way sync and scores. OPDS, PDF, CB7, OIDC, and KOReader/Kobo sync.
4. **Where may scrobbling live?** (a) In the server, which ranks highest because it covers every device, the browser included. (b) In the iPhone app; check whether reads in the app sync back to the server. (c) In a sidecar that reads server progress through its API and pushes to AniList; check maintenance.
5. **How does the iPhone get in?** Any one path is enough, ranked App Store app > PWA > sideloaded IPA. Scrobbling must work from the chosen path, and third-party apps count. Sideloading is through SideStore with a free Apple ID (6 App IDs left this week, a 3-app limit including SideStore), on iOS 27.2.1, in the US, so TrollStore and AltStore PAL are out. For IPAs, confirm a download exists, its latest date and its iOS support.
6. **What about cost?** Free first. Paid options (Kavita+, Komic+, paid Panels or Stump app, subscriptions) count only as fallbacks; report their dated prices and what they unlock. For Kavita+, document the price and how scrobbling works: per User, automatic, LN handling, trackers, two-way.
7. **Which candidates?**
   - Kavita + Kavita+.
   - Kavita kept, plus free iPhone tracker apps or a sidecar.
   - Komga and its iOS clients and Komga → AniList syncs; BookOrbit, Stump and Grimmory re-checked for trackers and IPAs.
   - Suwayomi-Server, re-added.
   - iPhone apps with trackers: Paperback, Aidoku, Tachimanga, Komic, KMReader, Yomu and others.
   - Anything newer from 2026.
8. **What's dropped without re-research?** Codex, Calibre-Web/CWA, Audiobookshelf, Ubooquity, Mango and LANraragi.
9. **What about migration?** Nothing imports Kavita progress. Losing progress is acceptable only if a switch clearly wins, and options that keep Kavita rank higher on a tie. Check whether anything can pull progress back from AniList.
10. **What are the weights?** Scrobbling (works from the iPhone, per User, automatic) 35%, Kavita feature parity 25%, iPhone reading quality 20%, cost 15%, maintenance 5%. Score each surviving option and show the arithmetic.
11. **What settles it?** A top pick, a runner-up, and a clear verdict on whether to stay on Kavita.
12. **What can't the note contradict?** Kavita 0.9.1.4 on homelab, tailnet-only behind Caddy. The four libraries and their types. Hardlinks and Folder Watching. The per-Series reading profiles. The PWA and Komic (free) on the iPhone. One account per User. Kavita+ never bought. No IdP. The note checks whether any tracker OAuth needs a public redirect URL, and keeps secrets as placeholders.

Round on the findings, 2026-11-26:

13. **Is the sidecar the pick?** No. The user won't run kavita-anilist-sync, so it's marked rejected and kept in the note for reference.
14. **What instead?** Stay on Kavita as it is, with no sidecar, no Kavita+ and no scrobbling for now. Watch [BookOrbit #2335](https://github.com/bookorbit/bookorbit/issues/2335) (AniList sync, a feature request opened 2026-11-24, `needs-triage` on 2026-11-26). When it ships and passes the gate, migrate to BookOrbit.
15. **What must BookOrbit's sync do before migrating?** Pass the brief's scrobbling must-haves:
    - each User links their own AniList account
    - automatic progress and status updates
    - reads in the iOS app count
    - light novels go to the Novel entry
16. **When are BookOrbit's other must-haves checked?** When #2335 ships, as a fresh research round: the per-Series reading mode, new-file pickup with hardlinks, the iOS app's reader modes, and migration cost.
17. **Does kmrs stay the runner-up?** Yes. Revisit both #2335 and kmrs in 2027-03.
18. **Should the Kavita page be corrected?** Yes. Its "AniList/MAL sync" needs Kavita+, which isn't bought.
19. **Is the research finished?** Yes.
