# Bastion

[modules/hosts/bastion/](../../../modules/hosts/bastion/) is a UGREEN DXP4800 Plus (Pentium
Gold 8505, 64 GiB): the OS NVMe holds the boot and LUKS state partitions, and three ZFS pools
made by hand hold the data. Any partition, format, pool, dataset, unlock, enrollment or firmware
change needs [approval](../../../CLAUDE.md#autonomy); **never** touch `tank`, `apps` or
`scratch` beyond the mounts in [data.nix](../../../modules/hosts/bastion/data.nix).

## Pools

`tank` (Immich, OpenCloud, media, Forgejo's repositories, and the game download cache and Garage's cache data, both rebuildable and outside the backups), `apps` (`/srv`, PostgreSQL, Forgejo, nixflix state,
the agent guest's disks, Garage's metadata) and `scratch` (Frigate, rebuildable) are encrypted with key files under `/persist/zfs`,
which the install carries and backups exclude; the password-manager copy beside the LUKS
passphrase is the only other one. Topology, quotas and key locations are not declared: the
operator pastes `zpool status` and `zfs get quota,keylocation`. The import units are not
restarted on a switch, which would unmount every dataset of the pool; mounts are `nofail`, so a
pool that fails to import leaves the host and SSH up. Sanoid snapshots only the datasets it
names, nonrecursively, and `tank` never hourly so its disks can sleep.

ZFS lags the newest kernel, so [kernel.nix](../../../modules/kernel.nix) boots nixpkgs' default
LTS series (`linuxPackages`), which ZFS always supports.

## Boot

The TPM2 token takes no PIN ([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)), so a stolen
box can unseal the LUKS key and, with it, the pool keys under `/persist/zfs`; accepted over a TPM
PIN.

## Network and power

It holds `192.168.2.2` on the homelab LAN and advertises the three LANs to the tailnet; it may
not open connections into the IoT and kids LANs, and forwards into them only from the tailnet
([networking.nix](../../../modules/hosts/bastion/networking.nix)).
[power.nix](../../../modules/hosts/bastion/power.nix) puts every PCI device but the NIC under runtime power management and sets the
two sysctls powertop would (no NMI watchdog, 15 s writeback); SATA link power comes from `ahci.mobile_lpm_policy`, and USB devices stay awake by default.

The stock cooler cannot hold the Pentium at the firmware's sustained power limit without the CPU
fan at full speed and the package throttling at 100 °C, so a udev rule in
[power.nix](../../../modules/hosts/bastion/power.nix) lowers its RAPL limits. A live switch does
not replay the `add` event; `sudo udevadm trigger --settle -s powercap` applies a changed cap, returning
only once udev has written it. fan2go
drives only the CPU fan, on a curve of the package temperature; the rear fan, which cools the
drives, stays on the firmware's curve. A sweep found the CPU fan spinning at PWM 32 and stopped at
24, so its floor sits a step above. The
[fan2go module](SKILL.md) hands the channel back to the firmware when fan2go stops.

The cap slows builds and CI, and the iGPU (Jellyfin, Frigate) shares its budget. When they feel
slow, the cap is the cause if, during a build, the package draws the cap's wattage while
`node_hwmon_temp_celsius{host="bastion",chip="platform_coretemp_0",sensor="temp1"}` stays well
below 100. On bastion, the draw over five seconds (a negative figure means the counter wrapped;
run it again), then a higher cap to try, lost at the next reboot:

```sh
z=/sys/class/powercap/intel-rapl:0
e=$(sudo cat $z/energy_uj); sleep 5; echo "package $(( ($(sudo cat $z/energy_uj) - e) / 5000000 )) W, cap $(( $(cat $z/constraint_0_power_limit_uw) / 1000000 )) W"
sudo -v; echo 15000000 | sudo tee $z/constraint_0_power_limit_uw >/dev/null
```

The cap trades build speed against fan noise: a build that holds the package below the fan2go
curve's full-speed point stays quieter, and one that reaches 100 °C throttles, so a higher cap
buys only heat. Lower the cap in the rule when builds run the fan flat out too long, raise it when
they are too slow; a cleaned or repasted cooler should allow up to the firmware's own limit again.

The IT8613's sensors come from the out-of-tree `it87` ([hardware.nix](../../../modules/hosts/bastion/hardware.nix)); its watchdog (in-tree `it87_wdt`) is armed by systemd, so the firmware watchdog stays off;
the UPS hooks drop to the power-saver profile on battery and cut UPS output after the pools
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
