# Syncthing usage reporting was on, on every device

- **Date:** 2026-11-22
- **Status:** resolved
- **Service:** [Syncthing](../services/syncthing.md) (follow-up 53)
- **Runbook:** none (one-off). The check for a new device is in [Syncthing § On the laptops](../services/syncthing.md#on-the-laptops).

## Symptom

While the Surface was being set up, its Syncthing options showed `urAccepted: 3`: anonymous usage reporting accepted at version 3. homelab's `config.xml` had `<urAccepted>3` as well, and SyncTrayzor on the Omen showed "Version 3". Everything else about the setup keeps Syncthing off the internet: discovery, relays and NAT traversal are off on every device. Usage reporting still sent statistics to Syncthing's usage-data server.

## Cause

Not established. Syncthing asks about usage reporting the first time its GUI is opened. On homelab and the Omen, that question was probably answered with Accept during the install, and nobody wrote it down. On the Surface, Syncthing had `3` about four minutes after its first start, before its GUI had been opened by hand. It could have come from SyncTrayzor or from a prompt clicked through in passing.

Related, on the Surface: SyncTrayzor was running straight after the installer finished, even though the plan said not to start it from the installer's last page. So Syncthing ran with the default options from 22:39 to about 22:43, before discovery, relays and NAT traversal were turned off. The only exposure was the device ID, announced to the global discovery servers. A device ID isn't a secret.

## Fix

- **Surface:** `PATCH /rest/config/options` with `{"urAccepted":-1}` through the local API. It then read back `-1`, with no restart needed.
- **Omen:** turned off by the user in SyncTrayzor, under Settings → General (2026-11-22, user, not read back).
- **homelab:** backup `config.xml.bak-20261122-53ur`, then Anonymous Usage Reporting set to Disabled in the GUI. `grep -o '<urAccepted>[^<]*' ~/docker/syncthing/data/config/config.xml` then printed `-1`.

## Lesson

Make usage reporting part of a new device's Syncthing options, next to discovery and relays, and read it back afterwards.
