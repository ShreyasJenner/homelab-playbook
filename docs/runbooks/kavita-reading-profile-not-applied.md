# A Kavita series opens with the wrong reader settings

## Symptom

- A series opens with the wrong reader settings, although a reading profile is bound to it or to its library: the paged reader instead of Webtoon, or a Dark page and the wrong font size instead of the LN profile's Paper page.
- It looks right on one device and wrong on another.

## Check

Run on homelab. It opens `kavita.db` read-only. Replace `<title>` with a word from the series name, in lower case.

```bash
mkdir -p ~/paste-out; {
sudo python3 - "$HOME/docker/kavita/config/kavita.db" '<title>' <<'EOF'
import sys, sqlite3, json
db = sqlite3.connect('file:%s?mode=ro' % sys.argv[1], uri=True)
db.row_factory = sqlite3.Row
ids = lambda s: json.loads(s) if s else []
libs = {r['Id']: r['Name'] for r in db.execute('SELECT Id, Name FROM Library')}
hit = {r['Id']: r for r in db.execute('SELECT Id, Name, LibraryId, Format FROM Series') if sys.argv[2] in (r['Name'] or '').lower()}
print('--- series: id | name | library | format (1 archive, 3 epub, 4 pdf)')
for s in hit.values(): print(s['Id'], '|', s['Name'], '|', libs[s['LibraryId']], '|', s['Format'])
print('--- profiles on these series or their libraries: id | name | kind (0 default, 1 own, 2 implicit) | series | libraries | devices | reader mode | theme | font | margin')
for p in db.execute('SELECT * FROM AppUserReadingProfiles'):
    s = set(hit) & set(ids(p['SeriesIds'])); l = {h['LibraryId'] for h in hit.values()} & set(ids(p['LibraryIds']))
    if p['Kind'] == 0 or s or l:
        print(p['Id'], '|', p['Name'], '|', p['Kind'], '|', sorted(s), '|', sorted(l), '|', ids(p['DeviceIds']), '|', p['ReaderMode'], '|', p['BookThemeName'], '|', p['BookReaderFontSize'], '|', p['BookReaderMargin'])
print('--- devices: id | name | last seen (UTC) | active')
for r in db.execute('SELECT Id, FriendlyName, LastSeenUtc, IsActive FROM ClientDevice'): print(' | '.join(str(x) for x in r))
EOF
} 2>&1 | tee ~/paste-out/kavita-profile-check.txt
```

The device in use is the active one with the latest Last Seen. Last Seen is in UTC, and the UI shows local time.

## Likely causes

When it opens a series, the reader takes the first of: an Implicit profile for that series, the series' profile, the library's profile, the Default profile. Any profile whose device list doesn't name the current device is skipped.

1. **The profile's device list doesn't name the device in use.** Its `devices` column lists ids, and the device in use isn't one of them. Either the profile was meant for one device only (LN profile was iPhone-only until 2026-11-27), or the browser came back as a new device with the same name after its site data was reset.
2. **A hidden Implicit profile outranks the binding.** A `kind 2` row names the series and the device in use (or has no device list). Kavita makes one when a setting is changed inside the reader without "update parent profile".
3. **The series isn't bound at all.** No `kind 1` row names the series or its library, so Default applies. New series in a library with no library binding start this way.
4. **The settings belong to another reader.** Font, margin and theme apply only to the EPUB reader (`format 3`). A CBZ or PDF opens the image or PDF reader, with its own settings.

## Fix

Back up the database first: an online SQLite backup to `kavita.db.bak-YYYYMMDD`, as Block 2 of the [2026-11-27 incident](../incidents/2026-11-27-kavita-ln-profile-skipped-on-windows.md) does. Then, in the UI as `kavita_admin`:

- **Cause 1:** Settings → Reading Profiles → the profile: untick every device, so it applies on all of them. Keep a device list only where the settings really differ per device.
- **Cause 2:** on the series, ⋯ → Clear Reading Profile, then ⋯ → Set Reading Profile. Clear removes the series' Implicit profiles on every device and unbinds it from every profile. Set Reading Profile alone doesn't remove them on a profile with no device list.
- **Cause 3:** bind the profile to the library (the library's ⋯ in the sidebar → Set Reading Profile), so every series in it, including ones added later, gets the profile.
- **Cause 4:** nothing to fix in the profile. Change the settings of the reader the series actually opens in.

Then rerun the Check, and open the series on the device in use without changing anything in the reader.

Undo: the same UI steps in reverse. As a last resort, restore the backup: `sudo docker stop kavita`, `cp -p` the backup over `kavita.db`, delete `kavita.db-wal` and `kavita.db-shm`, `sudo docker start kavita`. That also reverts reading progress since the backup.

## Related incidents

- [2026-11-23: series opened in paged mode although bound to the Webtoon profile](../incidents/2026-11-23-kavita-reading-profile-not-applied.md) (causes 1 and 2)
- [2026-11-27: LN profile skipped on Windows, and 12 of 18 light novels never bound](../incidents/2026-11-27-kavita-ln-profile-skipped-on-windows.md) (causes 1 and 3)
