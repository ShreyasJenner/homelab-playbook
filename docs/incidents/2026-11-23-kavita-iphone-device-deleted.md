# The iPhone's Kavita device was deleted while removing stale devices

- **Date:** 2026-11-23
- **Status:** resolved (2026-11-23)
- **Service:** [Kavita](../services/kavita.md) (`kavita_admin` account, Kavita 0.9.1.4)
- **Runbook:** none (one-off)
- **Source:** verified on homelab, 2026-11-23 (`~/fu67-check.txt` and `~/fu67-after.txt`, both deleted on 2026-12-07; read-only queries of `kavita.db`), and Kavita's source at tag `v0.9.1.4`.

## Symptom

During follow-up 67, stale devices 4, 5 and 6 were to be deleted under Settings → Device Manager → Client Devices. Afterwards `ClientDevice` showed device 2 (Safari on IOs, the iPhone) as `IsActive 0` too. LN profile was bound to device 2 only.

## Cause

The device cards show no ids, only names and dates, so the plan's "delete 4, 5 and 6" couldn't be matched to cards. The iPhone's card was deleted along with the stale ones.

Delete only marks a device inactive (`ClientDeviceService.DeleteDeviceAsync`). But every lookup that matches a returning client to a device (UI fingerprint, device fingerprint and fuzzy match in `IdentifyOrRegisterDeviceAsync`, `ClientDeviceRepository.GetClientDeviceByClientFingerprint`) only considers active devices, and the UI can't make a device active again. So the iPhone would come back as a new device, which LN profile's device list `[2]` doesn't name.

## Fix

1. Opened Kavita in Safari on the iPhone, which registered it as device 8 ("Safari on IOs").
2. Renamed device 8 to `Safari on iPhone` in Device Manager.
3. Settings → Reading Profiles → LN profile: ticked device 8.

Check: LN profile has `DeviceIds [8]`, and device 8 is active. The iPhone's old Implicit profiles stay in the database on device 2, where they no longer apply. Among them are swipe-off settings on Lucky★Star and A Bride's Story (Hatarakanai Futari's matched Default anyway), which need setting again in the reader if wanted.

Undo (this reverts all of follow-up 67, and any reading progress since): `sudo docker stop kavita`, copy `~/docker/kavita/config/kavita.db.bak-20261123` (an online SQLite backup taken just before) over `kavita.db` with `cp -p`, delete `kavita.db-wal` and `kavita.db-shm`, then `sudo docker start kavita`.

## Lesson

Tell device cards apart by Last Seen, which the UI shows in local time. A plan for that page names each card by name and Last Seen, not by id.
