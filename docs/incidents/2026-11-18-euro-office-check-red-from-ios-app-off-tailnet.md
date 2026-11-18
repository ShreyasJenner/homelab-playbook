# Euro-Office check RED because the iOS app was tested off the tailnet

- **Date:** 2026-11-18
- **Status:** resolved (no fault in the homelab)
- **Service:** [Euro-Office](../services/euro-office.md), [Nextcloud](../services/nextcloud.md)
- **Runbook:** none (one-off). Rerunnable check: `docs/runbooks/euro-office-check.sh`

## Symptom

Right after follow-up 37 moved the connector's internal addresses from the LAN address to the `office` Docker network, `euro-office-check.sh` returned `VERDICT=RED`. Every automated check passed, and so did `document_opens_tailnet`. `document_opens_public` failed: "The document just keeps loading". Every attempt failed the same way.

## Cause

The off-tailnet open was done in the **Nextcloud iOS app**, with Tailscale off. The app's account is on `https://drive.example.com`, which only resolves on the tailnet (ADR 0004). So the app couldn't reach Nextcloud at all. It showed the file list from its cache, and the editor waited forever. The script's step means a browser at the public URL, but its wording didn't say so.

## Ruled out

- **A regression from the address change:** Firefox on the phone, off the tailnet, opened a document through the public URL `https://homelab.tail0000.ts.net:10000`. A save on the tailnet updated the file's modified time, so Euro-Office's callback reaches Nextcloud on `http://nextcloud-app/`.
- **The server side:** all seven automated checks passed, before and after the LAN address was removed from `trusted_domains` (`VERDICT=GREEN`).

## Fix

None needed. The check script's off-tailnet steps now say to use a browser at the public URL, not the iOS app. The user is keeping the iOS app on `drive.example.com`, so it edits documents only on the tailnet. Changing its account to the public URL would make it work off the tailnet too.
