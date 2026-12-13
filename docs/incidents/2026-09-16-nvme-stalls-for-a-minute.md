# homelab's NVMe stalled for about a minute, four times

- **Date:** 2026-09-16, 10-11, 10-21 and 11-16 (the 10-21 one was found on 2026-11-14, the rest on 2026-12-13)
- **Status:** open. A trial change has been in place since 2026-12-13; check it in mid-March 2027 (follow-up 48)
- **Service:** [homelab](../hosts/homelab.md#disks), so every service on it
- **Runbook:** [homelab freezes for about a minute](../runbooks/server-freezes-for-a-minute.md)
- **Source:** verified on homelab, 2026-12-13 (`~/fu48-nvme.txt`, `~/fu48-nvme2.txt`, `~/fu48-load.txt`, `~/fu48-power.txt`)

## Symptom

The system disk, a 512 GB NVMe, stopped answering reads and writes. The kernel log shows the same sequence each time:

1. Dozens of `nvme nvme0: I/O tag … timeout, aborting`, each answered with `Abort status: 0x0`.
2. One `timeout, reset controller`.
3. Ten `I/O Error (sct 0x3 / sc 0x71)` lines, all reads.
4. `10/0/0 default/read/poll queues`: the drive is back.

| Stall (local time) | Days since the last one |
|---|---|
| Wed 2026-09-16 21:36 | none earlier in the journal, which starts on 2026-07-18 |
| Sun 2026-10-11 01:26 | 25 |
| Wed 2026-10-21 01:34 | 10 |
| Mon 2026-11-16 18:56 | 26 |

Each stall lasts about a minute: a request times out after 30 seconds, and the reset comes when it times out again. On 2026-11-16 the load average went from 0.7 to 47 while programs waited. Nobody reported a problem at the time.

**No data loss was seen.** The failed reads that were looked at were read-ahead (`flags 0x80700` and `0x84700`), which the kernel doesn't retry and programs don't depend on. No failed writes and no ext4 errors were logged. The kernel may limit how many of these errors it prints, so ten may not be all of them.

## Cause

**Most likely the drive's own firmware, hanging in a power-saving state.** That's what is left after the tests below; it isn't proven.

It's a known problem with this model. An open bug report (2026-10-14) shows the same log sequence on the same model in an AMD laptop. A commenter counts 13 resets in three months on an Intel laptop, on Arch's own kernel too. Those drives are another variant. As of 2026-12-12, nobody there had tried a fix.

Both kinds of power saving were on:
- **APST**, the drive's own sleep states. Linux allowed states that take up to 100 ms to leave (the default).
- **ASPM L1**, the PCIe link's sleep state.

## Ruled out

- **Load:** for the 15 minutes before the 2026-11-16 stall, the disk was under 2% busy. In the 26 days after it, it handled up to 227 MB/s of reads and 102 MB/s of writes without a stall.
- **Trim or a scheduled job:** on 2026-11-16, `fstrim` finished at 01:38, and the stall came at 18:56. No unit started in the 20 minutes before the last three stalls.
- **Heat:** 36–39 °C just before the 2026-11-16 stall. It has been hotter since (sensor peak 74 °C) without one.
- **A failing drive:** SMART says `PASSED`, with 0 media errors, 0 error log entries and 1% used. SMART doesn't record these stalls at all.
- **A bad PCIe link:** 0 PCIe errors of any kind since the 2026-11-09 boot, which covers the 2026-11-16 stall.
- **Lost interrupts:** there are no `completion polled` lines, and the drive only came back after a reset.

## Fix (a trial)

On 2026-12-13, both kinds of power saving were turned off for this drive, in a new file, `/etc/tmpfiles.d/nvme-power.conf`. It's applied at every boot, and it was applied at once with `systemd-tmpfiles --create`, without a restart:

```
w /sys/class/nvme/nvme0/power/pm_qos_latency_tolerance_us - - - - 0
w /sys/class/nvme/nvme0/device/link/l1_aspm - - - - 0
```

Afterwards the latency limit read `0`, and `lspci` showed `ASPM Disabled`. Whether the drive itself took the APST change wasn't read back (that needs `nvme-cli`), but the kernel logged no error. It hasn't been through a reboot yet.

Both were turned off together because the stalls are weeks apart, so testing one at a time would take months each.

**How it will be judged:** in mid-March 2027. Three months is longer than any stretch without a stall so far (60 days, from the start of the journal to the first one).
- **No stall by then:** resolved, and the setting stays.
- **A stall before then:** power saving isn't the cause. Next would be firmware, or a different drive.

**Undo:**
```bash
sudo rm /etc/tmpfiles.d/nvme-power.conf
echo 100000 | sudo tee /sys/class/nvme/nvme0/power/pm_qos_latency_tolerance_us
echo 1 | sudo tee /sys/class/nvme/nvme0/device/link/l1_aspm
```

**Not done: a firmware update.** The only newer version found was for another variant, and nothing shows that it helps. Whether Lenovo offers one for this drive wasn't checked.
