# Bastion

[modules/hosts/bastion/](../../../modules/hosts/bastion/) is a UGREEN DXP4800 Plus (Pentium
Gold 8505, 64 GiB): the OS NVMe holds the boot and LUKS state partitions, and three ZFS pools
made by hand hold the data. Any partition, format, pool, dataset, unlock, enrollment or firmware
change needs [approval](../../../CLAUDE.md#autonomy); **never** touch `tank`, `apps` or
`scratch` beyond the mounts in [data.nix](../../../modules/hosts/bastion/data.nix).

## Pools

`tank` (Immich, OpenCloud, media (outside the backups by design), Forgejo's repositories, and the game download cache, rebuildable and outside the backups), `apps` (`/srv`, PostgreSQL, Forgejo, nixflix state, the Minecraft worlds,
the agent guest's disks, Garage's metadata, Immich's thumbnails) and `scratch` (Frigate and Garage's cache data, both rebuildable, on one SSD without a mirror) are encrypted with key files under `/persist/zfs`,
which the install carries and backups exclude; the password-manager copy beside the LUKS
passphrase is the only other one. Topology, quotas and key locations are not declared: the
operator pastes `zpool status` and `zfs get quota,keylocation`. The import units are not
restarted on a switch, which would unmount every dataset of the pool; mounts are `nofail`, so a
pool that fails to import leaves the host and SSH up. Sanoid snapshots only the datasets it
names, nonrecursively, and `tank` never hourly so its disks can sleep. A switch to another system
first snapshots the same datasets as `@deploy-TIME` (`deploy-snapshot` in data.nix), one atomic
snapshot per pool, and keeps them two weeks, so an app whose upgrade migrated its data has the
state from before it in the snapshot that switch took, even after the rollbacks and retries that
follow take their own. It uses the booted system's `zfs`,
which matches the loaded module, skips a pool that is neither ONLINE nor DEGRADED and puts each call under a
timeout; a call stuck in uninterruptible I/O on a pool that fails mid-call still stalls activation. It wakes
`tank`'s disks on every deploy, and `deploy --boot` takes none, since it runs no activation.

ZFS can lag the newest kernel, so [kernel.nix](../../../modules/hosts/kernel.nix) boots nixpkgs' newest series only
while its ZFS module there is not marked broken, and the default LTS series (`linuxPackages`) otherwise. The it87
and UGREEN LED modules have no such mark: a kernel they do not build for fails bastion's build in CI.

## Boot

The TPM2 token takes no PIN ([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)), so a stolen
box can unseal the LUKS key and, with it, the pool keys under `/persist/zfs`; accepted over a TPM
PIN.

## Network and power

It holds `192.168.2.2` on the homelab LAN and advertises the three LANs to the tailnet. Only
tailnet clients routed through it may open connections into the IoT and kids LANs or to HTTPS
anywhere on the LANs, the gateway's admin page included; its own processes and whatever else it
forwards for may not ([networking.nix](../../../modules/hosts/bastion/networking.nix)). The
gateway admits bastion's address to its admin page, on its homelab address only, for tailnet
clients routed through bastion, so a local process (Wallos) that
fetches URLs a user or feed supplies would otherwise reach it; the WAN address, which the rules
here cannot name, is closed in the UniFi policy. The camera LAN stays open to everything but HTTPS, since go2rtc, its one
client, runs as a dynamic user no rule can name.
[power.nix](../../../modules/hosts/bastion/power.nix) puts every PCI device but the NIC under runtime power management and sets the
two sysctls powertop would (no NMI watchdog, 15 s writeback); SATA link power comes from `ahci.mobile_lpm_policy`, and USB devices stay awake by default.

A udev rule in [power.nix](../../../modules/hosts/bastion/power.nix) caps the package's sustained and
short-term power below the firmware's limits, trading some build speed for quiet fans. Everything on
the package shares the cap, Jellyfin's and Frigate's iGPU included. A live switch does not replay the
`add` event; `sudo udevadm trigger --settle -s powercap` applies a changed cap.

fan2go drives both fans on curves of the package temperature. A sweep found the CPU fan
spinning at PWM 32 and stopped at 24, so its floor sits a step above. The rear fan, a Noctua that
also cools the drives, never stops down to PWM 16 and is inaudible up to 192, so it idles at 96 and
reaches 192 at 65 °C, before the CPU fan leaves its floor at 75 °C, and passes it only above 85 °C.
The temperature is averaged over some 20 s, so a short burst does not rev the fans. At full
speed under full load the rear fan held the package some 7 °C cooler and the CPU fan a third slower
than at the firmware's floor. The
[fan2go module](SKILL.md) hands each channel back to the firmware when fan2go stops; on the
IT8613 a channel's manual PWM and its firmware curve's start value are one register, which is why
the module writes back the PWM it recorded before start.

When the package reaches 100 °C under load again (`node_cpu_package_throttles_total` grows), clean
the cooler first, then lower the cap. On bastion, the draw over five seconds (a negative
figure means the counter wrapped; run it again), then a cap to try, lost at the next reboot:

```sh
z=/sys/class/powercap/intel-rapl:0
e=$(sudo cat $z/energy_uj); sleep 5; echo "package $(( ($(sudo cat $z/energy_uj) - e) / 5000000 )) W, cap $(( $(cat $z/constraint_0_power_limit_uw) / 1000000 )) W"
sudo -v; echo 10000000 | sudo tee $z/constraint_0_power_limit_uw >/dev/null
```

The IT8613's sensors come from the out-of-tree `it87` ([hardware.nix](../../../modules/hosts/bastion/hardware.nix)); its watchdog (in-tree `it87_wdt`) is armed by systemd, so the firmware watchdog stays off;
the UPS hooks set the CPU's energy preference to `power` on battery ([ups.nix](../../../modules/hosts/bastion/ups.nix)) and cut UPS output after the pools
unmount. The front-panel LEDs ([leds.nix](../../../modules/hosts/bastion/leds.nix), out-of-tree
`led-ugreen` on the SMBus) show power, uplink and disk presence only, never activity: each blink
is SMBus traffic that wakes a core. A disk LED follows its `/dev/disk/by-id` device, so a new
disk gets an entry in [_disks.nix](../../../modules/hosts/bastion/_disks.nix), which the spin-down
rule in data.nix reads too.

## Firmware

After a CMOS reset load the defaults (F9), then: C states on, package limit C10, C6DRAM off;
Power Loss and State After G3 on; Wake on LAN on, Deep S5 off; TPM (Intel PTT) on; firmware
watchdog off; serial, Wi-Fi, Bluetooth, eMMC, HD audio, ISH, THC and the AQC113 10G port off;
ASPM L1 with L1.1/L1.2 on every enabled root port, ClockReq on the CPU ports; Secure Boot mode
Custom, Reset To Setup Mode before enrolling keys. The bays sit on an ASM1164 that reports every
port external, hence the `ahci` parameters in
[hardware.nix](../../../modules/hosts/bastion/hardware.nix). Check idle package C8 and C10
counters grow in `/sys/kernel/debug/pmc_core/package_cstate_show`.
