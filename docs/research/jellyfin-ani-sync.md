# Research: Ani-Sync, automatic AniList sync for anime watched in Jellyfin

```
Question:   Does the Jellyfin plugin Ani-Sync (vosmiic/jellyfin-ani-sync) give automatic, per-User
            AniList progress sync for anime watched in Jellyfin 12.2.0? How does it match episodes to
            AniList entries, and what would it take to set it up on homelab?
Researched: 2026-11-27, from the plugin's repo (README, wiki, source at tags v4.6b and v4.7, the
            plugin manifests, releases, issues and git history) and the GitHub API, Jellyfin's source
            at tag v12.2, AniList's API docs, the ARM server's README and live API, and the READMEs of
            the alternatives. No host access.
Fits:       Jellyfin 12.2.0 on homelab (Docker, tailnet-only behind Caddy)
```

The current setup is on the [Jellyfin service page](../services/jellyfin.md): Jellyfin 12.2.0 (`jellyfin/jellyfin`, untagged) in Docker, with separate movie, TV, anime and anime-movie libraries, an account per User, and the TheTVDB plugin for anime episode numbering. Anime are in `<Title> (<Year>) [tvdbid-<id>]` folders with TVDB seasons (`Season 01`, `SxxEyy`). Exposure is tailnet-only through [Caddy](../services/caddy.md) at `https://movies.example.com` ([ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md)). Nothing syncs to AniList today. The goal is the one the [Kavita note](kavita-alternatives.md) had for reading: each User's own AniList list gets their progress automatically, with no manual tracking.

Numbers that change over time come from the GitHub API and are from **2026-11-27**. "Open issues" counts issues only; the plugin has no open PRs. Nothing here was tried on the host. Plugin versions are named by their tags: `v4.7` is 4.7.0.0, and `v4.6b` is the beta 4.6.0.0.

## Summary

1. **Verdict: worth a trial. It is the closest fit found for the goal.** Ani-Sync runs inside Jellyfin, so there is no extra container. It hooks Jellyfin's server-side "playback stopped" event, so a finished episode counts from any client that reports playback to the server. It updates each User's own AniList list, through an AniList account that User links. And the library's TVDB naming is the metadata it handles best ([wiki](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Metadata-Downloader-Compatibility)). **Adopted 2026-11-27:** Jellyfin went to 12.4.0 on the `:12` tag, and stable 4.7 was installed, with only `bob-jellyfin` linked so far. The settings and test results are on the [Jellyfin page](../services/jellyfin.md).
2. **What it writes:** when an episode is played to completion (Jellyfin's 90% threshold), it sets AniList progress to that episode. It sets the status to watching, completed or rewatching, sets the start date on episode 1 and the finish date on the last episode, and raises the rewatch count. It never writes a score, and it never lowers progress.
3. **Version: the stable 4.7 can't be installed on 12.2.0.** Its `targetAbi` is 12.4.0.0, and Jellyfin hides or disables any plugin whose `targetAbi` is above the server's version. There are two ways in:
   - **(a) Recommended: update Jellyfin to 12.4 (released 2026-10-26), then install stable 4.7.**
   - **(b) Install the beta 4.6b on 12.2.0.** It targets 12.0.0.0, but it lacks 4.7's fix for AniList rewatch progress.

   The stable manifest also offers 4.4 on 12.2.0. That build was made for Jellyfin 10.11, so don't take it.
4. **Linking each User:** the admin registers one AniList API client, with its redirect set to `https://movies.example.com/AniSync/authCallback`, and enters its ID and secret in the plugin. Each User then authorizes that client with their own AniList account. The redirect is a browser redirect, so the device doing the linking only has to be on the tailnet. Nothing has to become public. AniList tokens last a year and can't be refreshed, so **each User re-links once a year**.
5. **Matching is the weak spot**, and the maintainer says so: "Shows that have multiple cours or odd seasons generally do not work well with this plugin, and we do not fix individual issues" ([issue template](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/.github/ISSUE_TEMPLATE/bug_report.md)). The plugin goes from the TVDB ID to the anime-lists XML, then to the AniDB ID, then to AniList through the ARM API. That chain works when the XML has the right mappings. It goes wrong where TVDB has one season and AniList two (#201, open). Specials (Season 00) and the anime movies fall back to title search. Keep **"Only change anime in Plan To Watch"** on (the default) and limit each User to the anime libraries.
6. **Maintenance:** GPL-3.0, 516 stars, effectively one maintainer, last commit 2026-10-27, 8 releases in 2026, 24 open and 127 closed issues. It's been rebuilt for each Jellyfin release since 10.7 (2022), with a lag: the 12.x stable came 7 weeks after Jellyfin 12.0.
7. **Secrets:** the AniList client secret and every User's access token are stored in plain text in the plugin's config XML (`~/docker/jellyfin/config/plugins/configurations/jellyfin-ani-sync.xml`, confirmed on the host 2026-11-27). That file is a secret, and it goes into the nightly restic snapshots.

## How it syncs

- **Trigger:** `SessionServerEntry` subscribes to Jellyfin's `ISessionManager.PlaybackStopped` event, and for each User in the session it calls `UpdateProviderStatus.Update(item, userId, e.PlayedToCompletion)` ([`SessionServerEntry.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/SessionServerEntry.cs)). Nothing is sent unless `playedToCompletion` is true, and the item is an Episode or a Movie ([`UpdateProviderStatus.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/UpdateProviderStatus.cs)).
- **The threshold is Jellyfin's, not the plugin's.** Jellyfin sets `PlayedToCompletion` when the stop position is past `MaxResumePct` (default 90) or within 1 s of the end. A video shorter than `MinResumeDurationSeconds` (default 300) counts as played once it's past `MinResumePct` (5). A client that reports no position counts as played ([`UserDataManager.UpdatePlayState`](https://github.com/jellyfin/jellyfin/blob/v12.2/Emby.Server.Implementations/Library/UserDataManager.cs), [`SessionManager.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/Emby.Server.Implementations/Session/SessionManager.cs), [`ServerConfiguration.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/MediaBrowser.Model/Configuration/ServerConfiguration.cs)). So an episode stopped at 85% isn't synced. It is synced later if the User finishes it.
- **Optional second trigger:** with **"Ticking watched updates providers?"** on (`watchedTickboxUpdatesProvider`, server-wide, off by default), marking a video as played in the UI queues an update too ([`UserDataServerEntry.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/UserDataServerEntry.cs)).
- **What it writes to AniList:** one `SaveMediaListEntry` mutation per update, with `mediaId`, `status`, `progress`, and, when they apply, `repeat`, `startedAt` and `completedAt` ([`AniListApiCalls.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Api/Anilist/AniListApiCalls.cs)). The rules, from `UpdateAnimeStatus` and `CheckUserListAnimeStatusBase` in `UpdateProviderStatus.cs`:
  - **Progress is the episode number** (after any episode offset from the mapping). It only moves forward: an update is skipped when AniList already shows that episode or later ("provider reports episode already watched").
  - **Status:** watching while episodes remain, and completed when the episode equals the entry's episode count. A one-episode entry (a movie or OVA) goes straight to completed.
  - **Dates:** `startedAt` is set to today when the entry is first added at episode 1, or when episode 1 is watched. `completedAt` is set to today on completion, but not during a rewatch.
  - **Rewatches:** with **"Automatically set completed shows as rewatching?"** on (the default), watching a completed entry sets it to rewatching. Finishing it again raises `repeat` by 1. With it off, completed entries are skipped. In 4.7, entries already in the Rewatching state get their progress updated; 4.6b skipped them ([#230](https://github.com/vosmiic/jellyfin-ani-sync/issues/230), fixed by the change in `CheckUserListAnimeStatusBase` between `v4.6b` and `v4.7`).
  - **Never written:** score, notes, private flag or custom lists. A request to prompt for a score on completion is open ([#218](https://github.com/vosmiic/jellyfin-ani-sync/issues/218)).
- **Other providers:** MyAnimeList, AniList, Kitsu (beta), Annict (limited), Shikimori and Simkl ([README](https://github.com/vosmiic/jellyfin-ani-sync#servicesproviders)). A User can link several, and each finished episode goes to every provider that User has linked. 4.7 also reads Shoko's provider IDs (from the Shokofin metadata plugin). That's a metadata source, not a sync target ([v4.7 release](https://github.com/vosmiic/jellyfin-ani-sync/releases/tag/v4.7)).

## Linking each User's AniList account

- **The admin registers one AniList API client.** Under AniList → Settings → Developer, create a client with the redirect URL `<endpoint>/AniSync/authCallback`, and copy its ID and secret into the plugin's config page ([Providers Setup](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Providers-Setup#anilist)). AniList accepts "any valid URI" as the redirect, but the one in the authorize request "must exactly match" the one in the client's settings. AniList clients "cannot be deleted once created" ([AniList auth](https://docs.anilist.co/guide/auth/), [authorization code grant](https://docs.anilist.co/guide/auth/authorization-code)).
- **`<endpoint>` is the plugin's "API endpoint" setting** (`callbackUrl`). If it's empty, the plugin builds the redirect from the request's local IP address and Jellyfin's own port ([`ApiAuthentication.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Api/ApiAuthentication.cs)). In a Docker container that would be the container's address and `8096`, which no browser can reach (inference from the code). Several Docker users in [#195](https://github.com/vosmiic/jellyfin-ani-sync/issues/195) had exactly this problem, with a redirect like `http://localhost:XXXX/AniSync/authCallback`. So here it must be set to `https://movies.example.com`. `<endpoint>/AniSync/apiUrlTest` answers "This is the correct URL." when it's right ([Installation & Config](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Installation-&-Config#api-endpoint)).
- **The flow is AniList's authorization code grant:**
  1. The plugin builds `https://anilist.co/api/v2/oauth/authorize?response_type=code&client_id=…&redirect_uri=…&state=…` for one Jellyfin User. The random `state` is kept in Jellyfin's in-memory cache for `authenticationLinkExpireTimeMinutes` (default 1440) ([`MemoryCacheHelper.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/MemoryCacheHelper.cs)).
  2. The person approves the client on AniList. AniList then sends their browser to `/AniSync/authCallback?code=…&state=…`, an anonymous endpoint ([`AniSyncController.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Api/AniSyncController.cs)).
  3. Jellyfin posts the code, with the client ID and secret, to `https://anilist.co/api/v2/oauth/token`. It stores the returned access token on that User's entry in the plugin config.
- **Who links:**
  - **Without extra plugins:** the admin picks a User on the config page, clicks Authorize, and sends that person the link. The wiki says to do one User at a time. Whoever opens the link binds *their* AniList account to *that* Jellyfin User, so each link belongs to one person.
  - **Self-service:** with **"Enable User Authentication Pages?"** on, each User gets an "AniSync Configuration" page in their own menu. There they can authorize, test and de-authorize, and set their own options. This needs the [Plugin Pages](https://github.com/IAmParadox27/jellyfin-plugin-pages) and File Transformation plugins, plus a restart ([wiki](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Installation-&-Config#enable-user-authentication-pages)). Both have a `Release-12.2.0.zip` in their 3.0.3.0 releases (2026-10-31 and 2026-10-28, GitHub API). The user endpoints only act for the signed-in User, unless that User is an admin ([`UserManagerExtensions.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Extensions/UserManagerExtensions.cs)).
- **Where tokens live (a secret):** the plugin keeps everything in its `PluginConfiguration`: `ProviderApiAuth[]` (client ID and secret), and per User `UserApiAuth[]` (access token, refresh token) ([`PluginConfiguration.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Configuration/PluginConfiguration.cs), [`UserApiAuth.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Configuration/UserApiAuth.cs)). The wiki warns that both are stored "in plain text on the server". Jellyfin writes a plugin's config to `<plugins>/configurations/<assembly name>.xml` ([`BasePluginOfT.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/MediaBrowser.Common/Plugins/BasePluginOfT.cs), [`BaseApplicationPaths.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/Emby.Server.Implementations/AppBase/BaseApplicationPaths.cs)). With plugins in `config/plugins/` on this host, that's `~/docker/jellyfin/config/plugins/configurations/jellyfin-ani-sync.xml` (derived, and confirmed on the host 2026-11-27). It holds `<ANILIST_CLIENT_SECRET>` and one `<ANILIST_ACCESS_TOKEN>` per User. A token gives "(almost) full access to a user's data", since AniList has no scopes ([AniList auth](https://docs.anilist.co/guide/auth/)). Only ever `grep` that file for a key, never print it. [Restic](../services/restic.md) backs up `~/docker`, so the tokens are in its encrypted snapshots, locally and in B2.
- **Token expiry:**
  - AniList access tokens "remain valid for 1 year", and "Refresh tokens are not currently supported" ([AniList auth](https://docs.anilist.co/guide/auth/)). The plugin stores refresh tokens only for MAL, Kitsu and Shikimori.
  - On a 401 it tries a refresh. For AniList that fails, and it logs "please manually re-authenticate the user via the Ani-Sync configuration page" ([`AuthApiCall.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Api/AuthApiCall.cs)). Nothing else alerts.
  - So a year after linking, a User's sync stops silently until they link again.
- **A quirk:** the callback starts the token exchange without awaiting it, and returns "Success! Received access token!" either way (`AuthCallback` in `AniSyncController.cs`). Always press **Test Authentication** afterwards. It shows the AniList user name when the token works.

## Matching a Jellyfin episode to an AniList entry

AniList has one entry per season or cour, and Jellyfin here has TVDB seasons, so the plugin has to translate. For each finished episode, `UpdateProviderStatus.Update` tries these in order ([`UpdateProviderStatus.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/UpdateProviderStatus.cs), [`AnimeListHelpers.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/AnimeListHelpers.cs)):

1. **An AniList ID on the series, for Season 1 only.** It's used directly. That ID only exists if a metadata plugin set it. The service page lists no AniList metadata plugin here.
2. **A TVDB ID on the series, or an AniDB ID on the season or series.** This goes through the **anime-lists XML**: `anime-list-full.xml` from [Anime-Lists/anime-lists](https://github.com/Anime-Lists/anime-lists), downloaded into Jellyfin's cache (`<cache>/anisync/`) and refreshed daily by the "AniSync Update Anime List" task ([`UpdateAnimeList.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Tasks/UpdateAnimeList.cs), [`TaskUpdateAnimeList.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Tasks/TaskUpdateAnimeList.cs)). The XML gives the AniDB ID and an episode offset. The plugin then asks the **ARM API** (`https://arm.haglund.dev/api/v2/ids?source=anidb&id=…`) for the matching AniList ID ([`AnimeOfflineDatabaseHelpers.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/AnimeOfflineDatabaseHelpers.cs)). ARM is built from [Fribb/anime-lists](https://github.com/Fribb/anime-lists) and refreshes every 24 hours. It can be self-hosted, and the plugin's "Custom ARM server base URL" points at it ([arm-server README](https://github.com/BeeeQueue/arm-server#readme)). The live API answered `anilist=21` for AniDB 69 (One Piece) on 2026-11-27. How the season is picked:
   - **Series with several seasons:** the plugin computes an absolute episode number by counting the episodes in earlier seasons. It matches that number against the XML's `<mapping-list>` ranges for that TVDB season, then falls back to the entry whose `defaulttvdbseason` and `episodeoffset` fit. The offset is subtracted from the episode number. [#215](https://github.com/vosmiic/jellyfin-ani-sync/issues/215) (absolute numbering in mapping-list shows) was closed 2026-11-16, and the fix is in the code as `FIX 2` in `GetAniDbByEpisodeOffset`.
   - **Series with one TVDB season:** the code returns the first XML row for that TVDB ID (`related.First()`). So a second cour that AniDB and AniList split into its own entry still lands on the first entry. That's [#201](https://github.com/vosmiic/jellyfin-ani-sync/issues/201) (open). The maintainer blamed missing offsets in the XML, and the reporter showed that a correct offset didn't help either.
3. **Title search** on AniList by the series name, or the movie name. This is used when there's no usable ID, or when ARM has no AniList ID for the AniDB entry. A result matches when its English, native, romaji or user-preferred title, or a synonym, equals the Jellyfin name or original title, ignoring case and symbols (`TitleCheck`, [`ClassConversions.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/ClassConversions.cs)). Then:
   - **Season 2 and later:** the plugin follows AniList's **Sequel** relations one step per season.
   - **An episode number past the entry's episode count:** it walks forward through sequels, marking each passed entry completed, so split cours get handled here.
   - **Season 00:** it looks among related side stories and alternative versions for one whose title contains the episode name.
   - **Adult entries** are skipped unless "Allow updating NSFW anime?" is on.

What that means here:

- **TV anime** carry TVDB IDs (the `[tvdbid-…]` folder tag), so they take path 2, the one the wiki rates "Best … Works with shows with multiple seasons, but not with movies" ([Metadata Downloader Compatibility](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Metadata-Downloader-Compatibility)). Whether every anime series in Jellyfin has its `Tvdb` provider ID set is Unverified on the host.
- **Specials (Season 00)** skip the ID path: the AniList branch requires `Season.IndexNumber != 0`. So they rely on the episode name appearing in a related entry's title. Monogatari's arcs in Season 00, under English titles, are the case most likely to miss.
- **Anime movies** have TMDB IDs, not AniList or AniDB IDs. A movie only uses an AniList ID that's set on the movie itself, because the ID-based AniList branch needs an episode. So the anime movies go by title search on the movie name.
- **On a failed match** the plugin logs `(AniList) Series not found`, or `Could not find next season` / `Could not find OVA`, and writes nothing. There's no queue, retry or notification.
- **On a wrong match** it updates the wrong entry. The wiki's guard is to tick **Only change anime in Plan To Watch** and to set **Libraries to check**, "the best case scenario would be to use both".
- **Fixes:** there's no mapping editor. You can correct the metadata, for example the series' provider IDs, or tag an episode, season or series `jas-ignore` so the plugin skips it ([`SyncHelper.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/SyncHelper.cs), from [#225](https://github.com/vosmiic/jellyfin-ani-sync/issues/225), in 4.5b and later).

## Settings

Per User (each User can set these on their own page when User pages are on; [`UserConfig.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Models/UserConfig.cs)):

| Setting | Default | Effect |
|---|---|---|
| Only change anime in Plan To Watch? (`PlanToWatchOnly`) | **on** | Only entries already on the User's AniList Planning list are touched. Watching entries (and, from 4.7, Rewatching entries) are always updated. Anything else is skipped, so a new show isn't added to the list ([#234](https://github.com/vosmiic/jellyfin-ani-sync/issues/234) shows the log). With it off, an unlisted show is added as watching or completed |
| Automatically set completed shows as rewatching? (`RewatchCompleted`) | **on** | Rewatching a completed show sets REPEATING and then raises the rewatch count |
| Libraries to check (`LibraryToCheck`) | none ticked | Only items in the ticked libraries count. With none ticked (an empty list), every library counts (`LibraryCheck` in `UpdateProviderStatus.cs`). Tick `anime` and `anime_movies` |

Server-wide ([`PluginConfiguration.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Configuration/PluginConfiguration.cs), [`ConfigPage.html`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Configuration/ConfigPage.html)):

- **The provider's settings:** client ID and secret, API endpoint, and "Callback Redirect URL", a page to send the browser to after a link. Leave it empty: putting the callback URL there breaks linking ([#195](https://github.com/vosmiic/jellyfin-ani-sync/issues/195)).
- **Data sources:** custom ARM server, and the anime list save location (the cache by default).
- **Behaviour:** "Ticking watched updates providers?", "Allow updating NSFW anime?", "Enable User Authentication Pages?", and the authentication link expiry.
- **Some per-User options only appear after clicking "Manual connect a user"** on the admin page ([#234](https://github.com/vosmiic/jellyfin-ani-sync/issues/234)).

**No per-episode threshold of its own**: it uses Jellyfin's played state (see [How it syncs](#how-it-syncs)).

**Two-way sync and backfill: manual only, from the admin's "Manual Sync" page** ([`ManualSync.html`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Configuration/ManualSync.html); the `/AniSync/sync` endpoint needs `RequiresElevation`):

- **Update Provider (backfill):** for each of the User's series and seasons, it takes the highest episode marked played, and runs it through the same update path. Plan-to-watch-only and the library filter still apply, and it waits 2 s between items ([`SyncProviderFromLocal.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Sync/SyncProviderFromLocal.cs)). Series only, so movies aren't backfilled.
- **Update Jellyfin (pull):** it reads the User's AniList, MAL or Kitsu list (Completed, Watching or both), maps entries back through ARM and the XML, and marks the matching Jellyfin episodes played ([`Sync.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Sync/Sync.cs)).
- **Neither runs on a schedule.**

## Compatibility with Jellyfin 12.2.0

| Build | Channel, date | `targetAbi` | Built against | On Jellyfin 12.2.0 |
|---|---|---|---|---|
| `v4.7` (4.7.0.0) | stable, 2026-10-27 | 12.4.0.0 | `Jellyfin.Controller` 12.4.0, net10.0 | **Not offered**, and disabled if copied in by hand |
| `v4.6b` (4.6.0.0) | beta, 2026-09-08 | 12.0.0.0 | `Jellyfin.Controller` 12.0.0, net10.0 | Offered from the beta manifest |
| `v4.4` (4.4.0.0) | stable, 2026-06-10 | 10.11.11.0 | `Jellyfin.Controller` 10.11.0, net9.0 | Offered from the stable manifest, but it's a 10.11 build |

Sources: [`manifest.json`](https://github.com/vosmiic/jellyfin-ani-sync/blob/master/manifest.json), [`beta-manifest.json`](https://github.com/vosmiic/jellyfin-ani-sync/blob/master/beta-manifest.json), and `jellyfin-ani-sync.csproj` at each tag.

- **Why 4.7 is out:** Jellyfin's catalogue drops any version whose `targetAbi` is above the server's version ("Only show plugins that are greater than or equal to targetAbi", [`InstallationManager.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/Emby.Server.Implementations/Updates/InstallationManager.cs)). A plugin on disk is loaded as supported only if `_appVersion >= targetAbi` ([`PluginManager.cs`](https://github.com/jellyfin/jellyfin/blob/v12.2/Emby.Server.Implementations/Plugins/PluginManager.cs)). 12.2.0 is below 12.4.0.0.
- **Why not 4.4:** there's no lower bound in that check (the minimum is 0.0.0.1), so 12.2.0 would list 4.4. But it was compiled against Jellyfin 10.11. If its types don't load, Jellyfin marks it NotSupported, the message being "references an incompatible version of one of the shared libraries" (`PluginManager.cs`). The maintainer made a separate 12.0 build for Jellyfin 12 ([#228](https://github.com/vosmiic/jellyfin-ani-sync/issues/228)). Whether 4.4 loads on 12.2 is Unverified. It also lacks the 2026 matching fixes (Shoko, sequels, split cours, absolute numbering), so it's not worth trying.
- **4.6b against 4.7:** the code differs only in a few places (`git diff v4.6b v4.7`):
  - entries in the Rewatching state now get progress updates (AniList and Shikimori)
  - Shikimori's domain and rewatch fixes
  - one unused Simkl property removed
  - the Jellyfin 12.4 packages

  Everything else in the 4.7 changelog was already in the 4.5b and 4.6b betas. The maintainer said 4.6b "is loading for me in Jellyfin v12" after "a very short test" ([#228](https://github.com/vosmiic/jellyfin-ani-sync/issues/228)). No issue reports it on 12.2 specifically, either working or broken.
- **12.x issues:** none open. [#233](https://github.com/vosmiic/jellyfin-ani-sync/issues/233) ("Settings page no longer accessible in Jellyfin 12.1", closed 2026-09-25) was closed by its reporter on finding the 12.x beta. That the admin page opens on 12.2.0 with 4.6b is Unverified.
- **Installing:**
  - **Repository (recommended by the README):** add `https://raw.githubusercontent.com/vosmiic/jellyfin-ani-sync/master/manifest.json` under Dashboard → Plugins → Repositories, then install Ani-Sync from the Catalogue.
  - **Beta:** add the beta manifest `…/master/beta-manifest.json`. The README warns that it "will replace your version with the latest beta release", for "use at your own risk".
  - **Manual:** take the release zip matching your Jellyfin version (for example `12.4.0.-.ani-sync_4.7.0.0.zip`) and put its `meta.json` and `jellyfin-ani-sync.dll` in `plugins/ani-sync`, then restart ([README](https://github.com/vosmiic/jellyfin-ani-sync#installation)). Here that means `~/docker/jellyfin/config/plugins/`.
- **Jellyfin itself:** 12.2 came out 2026-10-05, 12.3 on 2026-10-21 and 12.4 on 2026-10-26 (GitHub releases). The image here is untagged (`latest`), so a pull and recreate would move to 12.4 or later. What changed in 12.3 and 12.4 wasn't checked (Unverified). Read their release notes, and back up `config/`, before updating.

## Maintenance

As of 2026-11-27 (GitHub API and git history):

- **Repo:** created 2022-01-02, 516 stars, 37 forks, **GPL-3.0**, not archived, wiki last edited 2026-02-12.
- **Activity:** last commit 2026-10-27 ("updating manifest"). 44 commits in the last 12 months: 31 by `vosmiic`, 13 by seven contributors.
- **Releases in 2026:** 4.0b (02-12), 4.1 (03-12), 4.2b (04-29), 4.3b (05-01), 4.4 (06-10), 4.5b (09-03), 4.6b (09-08), 4.7 (10-27). Stables come every 2–4 months, with betas between.
- **Issues:** 151 in all, 24 open and 127 closed. There are 59 PRs, all closed, 2 of them unmerged. Feature ideas go to Discussions.
- **Maintainers:** one. `vosmiic` has 345 commits, and "Patrick" has 170, all between 2022-01-02 and 2022-06-15. That may be the same person under an earlier git name (Unverified). The README: "While I may not commit to the plugin too often, I am still maintaining it."
- **How it followed Jellyfin:** 10.9 was supported by 3.0 as an "unstable" build, and 10.11 by 3.8 on 2025-10-20. For 12.x, the 4.6b beta came the day Jellyfin 12.0 shipped (2026-09-08), and the stable 4.7 a day after 12.4 (2026-10-26). There was no stable build for 12.0–12.3. Expect that lag again on the next Jellyfin bump.
- **Outside dependencies:** the public ARM API (one person's service, self-hostable), the anime-lists XML on GitHub, and AniList's API. The README notes that manami-project's anime-offline-database was archived on 2026-07-04, and Fribb/anime-lists, which feeds ARM, now pulls from a continuation (cedya77/anime-offline-database).

## Known problems from the issue tracker

- **Rate limits:**
  - **AniList's limit:** 90 requests a minute, "currently in a degraded state and … limited to 30 requests per minute" ([AniList rate limiting](https://docs.anilist.co/guide/rate-limiting), 2026-11-27).
  - **The plugin's spacing:** it leaves a 5-second marker per provider after each authenticated call, and the next call waits while it's there. It backs off 2 minutes when `X-RateLimit-Remaining` reaches 0, and retries a 429 after 20 s, then 40 s, up to 3 attempts ([`AuthApiCall.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Api/AuthApiCall.cs), [`MemoryCacheHelper.cs`](https://github.com/vosmiic/jellyfin-ani-sync/blob/v4.7/jellyfin-ani-sync/Helpers/MemoryCacheHelper.cs)). This came from [#213](https://github.com/vosmiic/jellyfin-ani-sync/issues/213), closed 2026-04-29, which said not every AniList call honoured the old limit.
  - **A probable gap:** AniList sends `X-RateLimit-Reset` as a Unix timestamp, and the plugin parses it with `DateTimeOffset.TryParse`, so that branch probably never fires (inference from the code).
  - **In practice:** an episode on the ID path costs about two AniList calls, a fetch and a save (inference from the code), so normal watching is far under the limit. A large backfill is where it could hit 429s.
- **AniList outages:** in [#229](https://github.com/vosmiic/jellyfin-ani-sync/issues/229) (open, 2026-09-12), "Episodes aren't synced to Anilist due to a bad request". A commenter tied it to a site-wide AniList API problem. A failed update isn't retried later.
- **Mis-matches** (open unless marked):
  - **[#201](https://github.com/vosmiic/jellyfin-ani-sync/issues/201):** a split cour on one TVDB season updates the first entry. This is the one most likely to matter here, because the library follows TVDB.
  - **[#222](https://github.com/vosmiic/jellyfin-ani-sync/issues/222):** a rewatch ignores the XML mapping and sends the TVDB episode number. Hunter x Hunter S02E01 went in as episode 1, not 59.
  - **[#184](https://github.com/vosmiic/jellyfin-ani-sync/issues/184):** Shoko-organised Dan Da Dan season 2 was treated as season 1.
  - **[#206](https://github.com/vosmiic/jellyfin-ani-sync/issues/206)** (closed): Spice & Wolf season 2 was marked as an OVA.
  - **[#128](https://github.com/vosmiic/jellyfin-ani-sync/issues/128):** TVDB episode translation.
- **Rewatch quirks:**
  - **[#236](https://github.com/vosmiic/jellyfin-ani-sync/issues/236)** (open, 2026-10-12): finishing an anime the first time also marked it rewatched on AniList.
  - **[#230](https://github.com/vosmiic/jellyfin-ani-sync/issues/230)** (closed 2026-09-22): Rewatching entries weren't updated. It's fixed in 4.7, not in 4.6b.
- **Duplicate updates:** in [#149](https://github.com/vosmiic/jellyfin-ani-sync/issues/149) (closed 2024-11-06), autoplay into the next episode marked both episodes watched on AniList. Swiftfin had reported two playback stops. No newer report was found.
- **Linking:** [#195](https://github.com/vosmiic/jellyfin-ani-sync/issues/195) (open), "The code field is required" after the AniList redirect. It was reported several times, mostly on Docker, and one cause was filling in "Callback Redirect URL". [#188](https://github.com/vosmiic/jellyfin-ani-sync/issues/188) (closed, not planned) was a Docker token exchange returning `Unauthorized`.
- **Token expiry:** no issue was found. From the docs and code above, each User's sync stops silently after a year.

## Alternatives (not researched in depth)

Repo figures are from the GitHub search API, 2026-11-27.

| Option | What it is | Per User | State |
|---|---|---|---|
| [AniBridge](https://github.com/anibridge/anibridge) | A Docker service that syncs "watch status, progress, ratings, reviews, and start/completion dates" from Plex, Jellyfin or Emby to AniList, MAL or Trakt, with "Multi-User & Multi-Profile" ([README](https://github.com/anibridge/anibridge#key-features)) | Yes, by profile | 214 stars, last push 2026-10-24. It would be a second container |
| [CrossWatch](https://github.com/cenodude/CrossWatch) | A sync hub whose "Watcher reports playback from Plex, Emby, Jellyfin … to supported trackers", AniList among them, also by webhooks, with anime ID mapping "powered by AniBridge and animeApi" ([README](https://github.com/cenodude/CrossWatch#scrobbling)) | Yes ("Multiple accounts, separate profiles") | 1,025 stars, last push 2026-11-27. A second container |
| [jellyfin-webhook-anilist-scrobbler](https://github.com/sjorge/jellyfin-webhook-anilist-scrobbler) | A Jellyfin Webhook plugin call plus a small Bun binary. It needs the AniList metadata plugin, for AniList IDs ([README](https://github.com/sjorge/jellyfin-webhook-anilist-scrobbler#readme)) | One instance per User | 0 stars, last push 2026-01-09 |
| [shoko-anilist-scrobble](https://github.com/crowquillx/shoko-anilist-scrobble) | A Shoko Server plugin: "Watch an episode in Jellyfin. Shokofin tells Shoko. This plugin hears that save and sets AniList progress". It runs on daily Shoko builds only ([README](https://github.com/crowquillx/shoko-anilist-scrobble#readme)) | Unverified | 0 stars, last push 2026-08-28. Needs Shoko Server plus Shokofin, and the anime library moved to Shoko's metadata |
| [StuxieDev/MyAnimeListPlugin](https://github.com/StuxieDev/MyAnimeListPlugin) | A Jellyfin plugin with "MyAnimeList anime metadata, and watch status sync with MyAnimeList, AniList, Kitsu, Annict, S…" (repo description) | Unverified | 1 star, last push 2026-11-15. Its provider list mirrors Ani-Sync's (Unverified whether it's a fork) |

## Setup on homelab, if it's adopted

- **Jellyfin version first:**
  - **Either update to 12.4 and install stable 4.7.** This is the recommended path: it's the stable channel, and it has the rewatch fix.
  - **Or stay on 12.2.0 and install 4.6b from the beta manifest.** Take the plugin folder backup first, as was done for Subtitle Extract (`~/jellyfin-plugins.bak-YYYYMMDD`).
- **AniList client:** register one client on the admin's AniList account, with the redirect `https://movies.example.com/AniSync/authCallback`, exactly as written. Enter `<ANILIST_CLIENT_ID>` and `<ANILIST_CLIENT_SECRET>` on the plugin page. Their only stored copy is the plugin XML above. Keep a copy in Vaultwarden if wanted, never in the Playbook.
- **API endpoint:** set it to `https://movies.example.com`, then open `https://movies.example.com/AniSync/apiUrlTest` from a tailnet device. Caddy proxies the whole host name to `localhost:8167`, so the `/AniSync/` paths need no new route (inferred from the [Caddy page](../services/caddy.md), and confirmed 2026-11-27: `apiUrlTest` answered through Caddy).
- **Exposure stays tailnet-only.** In the authorization code grant, AniList never calls Jellyfin. It redirects the User's *browser* to the callback, and the token exchange is an outbound call from Jellyfin to `anilist.co` ([AniList docs](https://docs.anilist.co/guide/auth/authorization-code), `ApiAuthentication.cs`). So whoever links must do it on a device with Tailscale connected. Otherwise `movies.example.com` won't resolve to the tailnet address, and the code is lost. They can open the same link again within its expiry. No Funnel, and no change to [ADR 0004](../adr/0004-tailnet-by-default-funnel-for-documents.md).
- **Outbound calls from the container:** `anilist.co` and `graphql.anilist.co`, `arm.haglund.dev`, and `api.github.com` plus `raw.githubusercontent.com` for the daily XML.
- **The nightly 02:30 backup stops Jellyfin.** That clears pending link states, which live only in memory (inference). A link made before 02:30 has to be made again after.
- **Per User:**
  - Link each User, one at a time, or turn on User pages, which means installing Plugin Pages and File Transformation from `https://www.iamparadox.dev/jellyfin/plugins/manifest.json`.
  - Leave **Plan To Watch only** on, and tick only the `anime` and `anime_movies` libraries.
  - Each User adds what they're about to watch to their AniList Planning list, since with that setting nothing new is added.
- **Before trusting it:** watch one TVDB-numbered episode, one later-season episode and one anime movie as a test User. Then check Jellyfin's log for the `jellyfin_ani_sync` lines, which name the path taken and the entry found, and check the AniList entry. Only run **Update Provider** (backfill) after that, one User at a time.
- **Renewal:** put a reminder at each User's link date plus 11 months. A dead token only shows as a log line.
- **Playbook changes:** made on 2026-11-27. The [Jellyfin page](../services/jellyfin.md) has the plugin, its settings, the plugin XML as a file holding secrets, and the yearly re-link. The stack table in the [host page](../hosts/homelab.md) didn't change.

## Sources

Retrieved 2026-11-27.

- vosmiic/jellyfin-ani-sync on GitHub:
  - [README](https://github.com/vosmiic/jellyfin-ani-sync#readme), and the wiki pages Home, [Installation & Config](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Installation-&-Config), [Providers Setup](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Providers-Setup) and [Metadata Downloader Compatibility](https://github.com/vosmiic/jellyfin-ani-sync/wiki/Metadata-Downloader-Compatibility) (wiki git, last edit 2026-02-12)
  - `manifest.json`, `beta-manifest.json`, `unstable-manifest.json` and `jellyfin-ani-sync/build.yaml` (`master` at `7a3d395`, 2026-10-27)
  - Source at tags `v4.7` and `v4.6b`: `SessionServerEntry.cs`, `UserDataServerEntry.cs`, `UpdateProviderStatus.cs`, `Plugin.cs`, `Api/{ApiAuthentication,AuthApiCall,AniSyncController}.cs`, `Api/Anilist/AniListApiCalls.cs`, `Helpers/{AnimeListHelpers,AnimeOfflineDatabaseHelpers,MemoryCacheHelper,GraphQlHelper,ClassConversions,SyncHelper}.cs`, `Sync/{Sync,SyncProviderFromLocal}.cs`, `Tasks/{UpdateAnimeList,TaskUpdateAnimeList}.cs`, `Configuration/*`, `Models/UserConfig.cs`, `Extensions/UserManagerExtensions.cs`, `jellyfin-ani-sync.csproj`, `.github/ISSUE_TEMPLATE/bug_report.md`; and `git diff v4.6b v4.7`
  - GitHub API: `repos/vosmiic/jellyfin-ani-sync`, `…/releases`, `…/issues?state=all` (all 210 issues and PRs), and the comments on #195, #201, #213, #228, #229, #233, #234 and #236
- Jellyfin source at tag `v12.2` (`SharedVersion.cs` says 12.2.0): `Emby.Server.Implementations/Updates/InstallationManager.cs`, `Emby.Server.Implementations/Plugins/PluginManager.cs`, `Emby.Server.Implementations/Session/SessionManager.cs`, `Emby.Server.Implementations/Library/UserDataManager.cs`, `Emby.Server.Implementations/AppBase/BaseApplicationPaths.cs`, `MediaBrowser.Common/Plugins/BasePluginOfT.cs`, `MediaBrowser.Model/Configuration/ServerConfiguration.cs`; and the release dates from `repos/jellyfin/jellyfin/releases`
- AniList: [auth getting started](https://docs.anilist.co/guide/auth/), [authorization code grant](https://docs.anilist.co/guide/auth/authorization-code), [rate limiting](https://docs.anilist.co/guide/rate-limiting)
- ARM: [BeeeQueue/arm-server README](https://github.com/BeeeQueue/arm-server#readme), and a live `GET https://arm.haglund.dev/api/v2/ids?source=anilist&id=21`
- Plugin Pages: [README](https://github.com/IAmParadox27/jellyfin-plugin-pages#readme); the releases of Plugin Pages and File Transformation (GitHub API)
- Alternatives: the READMEs of anibridge/anibridge, cenodude/CrossWatch, sjorge/jellyfin-webhook-anilist-scrobbler and crowquillx/shoko-anilist-scrobble; GitHub `search/repositories?q=jellyfin+anilist`

## Brief

Round 2026-11-27, set by the request. Questions 1–9 weren't grilled with the user. The install decisions that followed the same day are 10–15.

1. **What does it do, and what triggers a sync?** Jellyfin's playback-stopped event, when the episode was played to completion (90% by default). It writes progress, status, start and finish dates, and the rewatch count, but no score. It also supports MAL, Kitsu, Annict, Shikimori and Simkl ([How it syncs](#how-it-syncs)).
2. **Is it per User, and how is an account linked?** Yes. The admin registers one AniList client, and each User authorizes it through AniList's code grant, self-service with User pages. Tokens are stored in plain text in the plugin XML and last a year ([Linking](#linking-each-users-anilist-account)).
3. **How does it match?** It uses an AniList ID on the series first. Otherwise it goes from the TVDB or AniDB ID through the anime-lists XML and ARM to AniList, and as a last resort it searches by title. It's weak on split cours within one TVDB season, specials and movies, and a failed match only writes a log line ([Matching](#matching-a-jellyfin-episode-to-an-anilist-entry)).
4. **What can be configured?** Plan-to-watch only, rewatch, and a library filter per User; there's no threshold of its own. A manual backfill and a manual pull from AniList exist, both admin-only ([Settings](#settings)).
5. **Does it work with Jellyfin 12.2.0?** Only the beta 4.6b, since stable 4.7 needs 12.4. Installation is through a plugin repository URL, or by hand with the DLL and `meta.json` ([Compatibility](#compatibility-with-jellyfin-1220)).
6. **Is it maintained?** Yes, by one maintainer. Last commit 2026-10-27, 8 releases in 2026, 24 open issues, GPL-3.0 ([Maintenance](#maintenance)).
7. **What problems would matter here?** The #201 split cours, rewatch quirks, AniList's degraded 30/min limit with no retry of failed updates, Docker linking pitfalls, and the yearly token expiry ([Known problems](#known-problems-from-the-issue-tracker)).
8. **What else does the same job?** AniBridge, CrossWatch, a webhook scrobbler, and a Shoko plugin. Each would be a second service or a different metadata stack ([Alternatives](#alternatives-not-researched-in-depth)).
9. **Does it fit this homelab?** Yes, with no Exposure change, since linking only needs a tailnet browser. The verdict: try it, on Jellyfin 12.4 with stable 4.7 ([Setup](#setup-on-homelab-if-its-adopted), [Summary](#summary)).

Install decisions, 2026-11-27 (grilled with the user):

10. **Which Jellyfin version?** Jellyfin is pinned to `jellyfin/jellyfin:12`. It gets 12.x releases, but a 13.0 doesn't arrive through `stacks.sh update` before Ani-Sync has a build for it.
11. **Who links, and how?** Only `bob-jellyfin` for now. The admin sends each User the authorize link, so User pages and their two extra plugins aren't installed. The AniList client is on the user's AniList account.
12. **Plan To Watch only?** On, so a wrong match can't add an entry. The cost is that a show must be on Planning before it syncs. Asked whether the library could fill Planning: Ani-Sync can't, and the user kept the setting rather than write a script for it.
13. **Libraries and the tick?** Only `anime` and `anime_movies`. "Ticking watched updates providers" is on (the user's choice; it was recommended off), so marking an episode played syncs too.
14. **Backfill and pull?** Backfill each User with Update Provider after a test, and never pull into Jellyfin. The user stopped after two tests, so no backfill has been run.
15. **Expiry and alerts?** A dated follow-up to re-link, and a Loki → ntfy alert on the plugin's log lines as a later follow-up.
