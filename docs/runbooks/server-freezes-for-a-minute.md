# homelab freezes for about a minute

## Symptom

- Every service hangs at once, or SSH stops responding, and about a minute later everything works again.
- The load average jumps (to 47 on 2026-11-16) while the CPU has little to do.
- The kernel log has `nvme nvme0: I/O tag … timeout, aborting`.

## Check

Read-only:

```bash
# One line per NVMe stall, for every boot in the journal
sudo journalctl _TRANSPORT=kernel --no-pager -o short-iso | grep -i -E 'nvme.*(timeout, reset controller|controller is down)' | cut -c1-160
# Is the power-saving fix active? Expect 0, 0 and "ASPM Disabled"
sudo cat /sys/class/nvme/nvme0/power/pm_qos_latency_tolerance_us; cat /sys/class/nvme/nvme0/device/link/l1_aspm
sudo lspci -s 81:00.0 -vv | grep LnkCtl:
# Is the drive itself healthy?
sudo smartctl -H -A -l error /dev/nvme0n1 | grep -E 'overall-health|Media and Data|Error Information Log|Percentage Used|Temperature:'
```

## Likely causes

| What the check shows | Cause |
|---|---|
| A stall at the time of the freeze, **before 2026-12-13** or with the fix not active | The NVMe hanging, most likely in a power-saving state |
| A stall at the time of the freeze, **with the fix active** | Power saving isn't the cause. Reopen the incident's other options: firmware, or a different drive |
| Media errors or error log entries above 0, or health not `PASSED` | The drive is failing. Check that the [last backup](../services/restic.md) worked, and replace it |
| No stall at that time | Not the NVMe. For a slow network, see [The server's Wi-Fi downlink is stuck at a low rate](server-wifi-downlink-stuck-low.md) |

## Fix

- **During a stall:** wait. The kernel resets the drive after about a minute and it recovers by itself. Don't cut the power.
- **Power-saving fix not active:** if `/etc/tmpfiles.d/nvme-power.conf` is there, run `sudo systemd-tmpfiles --create /etc/tmpfiles.d/nvme-power.conf`. If it's missing (after a reinstall, say), its contents are in the [incident](../incidents/2026-09-16-nvme-stalls-for-a-minute.md#fix-a-trial).
- **After a different drive is fitted:** delete that file. It's only for the NVMe.

## Related incidents

- [2026-09-16: homelab's NVMe stalled for about a minute, four times](../incidents/2026-09-16-nvme-stalls-for-a-minute.md) (open)
