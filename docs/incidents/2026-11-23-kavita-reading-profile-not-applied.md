# Kavita opened series in paged mode although their reading profile says Webtoon

- **Date:** 2026-11-23
- **Status:** resolved
- **Service:** [Kavita](../services/kavita.md) (manga reader, `kavita_admin` account)
- **Runbook:** [A Kavita series opens with the wrong reader settings](../runbooks/kavita-reading-profile-not-applied.md) (written at the second occurrence, 2026-11-27)
- **Source:** verified on homelab, 2026-11-23 (`~/kavita-profile-check.txt`, read-only queries of `kavita.db` and the Kavita log). Kavita 0.9.1.4.

## Symptom

The user made a reading profile, **Webtoon** (Reader mode Webtoon), and bound it to five series: Nichijou, Gintama, Feng Shen Ji, Is the Order a Rabbit and Kubera. Opening Kubera in Firefox on Windows still gave the paged Left-Right reader. The user saw the same on every device, and it had never worked.

## How Kavita picks a profile

When the manga reader opens a series, Kavita takes the first match in this order:

1. an **Implicit** profile for that series;
2. the profile bound to the **series**;
3. the profile bound to the **library**;
4. the **Default** profile.

A profile with a device list is skipped on any device not in it. Within each step, a profile bound to the current device wins. An empty list means every device.

Kavita creates an Implicit profile by itself, per series and device, 300 ms after any setting is changed inside the reader. Implicit profiles aren't shown under Settings → Reading Profiles.

Source: `Kavita.Database/Repositories/AppUserReadingProfileRepository.cs` `GetProfileForSeries`, `UI/Web/src/app/_services/reading-profile-session.service.ts`, and the wiki's [Reading Profiles](https://wiki.kavitareader.com/guides/user-settings/reading-profiles/) page. All on `develop`, read 2026-11-23.

## Cause

Two separate causes, depending on the device.

1. **The Windows browser wasn't in the profile's device list.** Webtoon (profile 43) was bound to devices `[1,6,2]`: Firefox on Linux, Firefox on Windows and Safari on iOS. Kavita (`ClientDevice` table) had **two** entries named "Firefox on Windows":
   - device 6, last seen 2026-10-12;
   - device 7, first seen 2026-11-16 23:16 UTC with a new UI fingerprint, and the one in use.

   Picking devices by name at 11:35 that day chose the stale one. On device 7, Kavita skipped Webtoon. Kubera has no Implicit profile, so it fell through to the Default profile, which is Reader mode Left-Right (`ReaderMode 0`). Why the Windows browser got a new fingerprint is unknown; its site data may have been cleared (unverified).
2. **Implicit profiles outranked the binding on some series and devices.** Gintama on the iPhone had one with `ReaderMode 0` (profile 44), so it opened Left-Right. Feng Shen Ji (iPhone) and Is the Order a Rabbit (iPhone, and Windows device 7) had Implicit profiles that happened to say Webtoon. They hid the real profile even so.

   Setting Is the Order a Rabbit to Webtoon again (`POST /api/reading-profile/series/69` at 11:32:18) didn't remove its Implicit profiles: both were still there afterwards. Only **Clear Reading Profile** removed them. The wiki says assigning a profile removes them.

## Ruled out

Each was checked in `AppUserReadingProfiles`:

- **Wrong values in the profile:** Webtoon had `ReaderMode 2` (Webtoon). Reading direction holds only LTR/RTL, so "vertical" is the reader mode, not the direction.
- **The binding not saved:** all five series were in its `SeriesIds`.
- **Kavita issue [#4919](https://github.com/Kareadita/Kavita/issues/4919)** (a Default profile bound to series overrides everything, fixed in 0.9.2): the Default profile's `SeriesIds` and `LibraryIds` were `[]`.
- **A save bug in the reader:** the one fixed in 0.9.1.4 doesn't apply, since the server runs 0.9.1.4. Every reading-profile request in the log answered `200`.

## Fix

In Kavita's UI, as `kavita_admin`:

1. Settings → Reading Profiles → Webtoon: all devices unticked, so the profile applies on every device (`set-devices?profileId=43` at 11:44:43).
2. Gintama, Feng Shen Ji and Is the Order a Rabbit: ⋯ → Clear Reading Profile (11:45, which also unbound them), then ⋯ → Set Reading Profile → Webtoon (11:48).

Check: Webtoon has `DeviceIds []` and all five series, and no Implicit profile is left on any of them. Kubera then opened in Webtoon mode in Firefox on Windows (user, 2026-11-23).

Undo: bind Webtoon to devices 1, 6 and 2 again. The Implicit profiles that were cleared are gone, and the reader makes new ones the next time a setting is changed.

## Left over

- The other two profiles have the same traps. Manga Reading profile is bound to device `[1]` and LN profile to device `[2]`. 18 Implicit profiles remain, several on those profiles' series. For example, Implicit profile 8 opens Nozaki-kun in Webtoon on Linux, over Manga Reading profile's Left-Right. Stale device entries 4, 5 and 6 are still listed. Follow-up 67, **done 2026-11-23**: Nozaki-kun moved to Default (single page, right to left), Hakumei & Mikochi bound to Manga Reading profile, which now covers both desktop browsers, LN profile given Tap to paginate, and devices 4, 5 and 6 deleted. The current state is on the [Kavita page](../services/kavita.md). On the way, the iPhone's device was deleted too ([2026-11-23](2026-11-23-kavita-iphone-device-deleted.md)).
- When a reader setting is changed, the reader offers to update the profile ("update parent profile"). Without that, the change stays in a hidden Implicit profile for that series and device.
