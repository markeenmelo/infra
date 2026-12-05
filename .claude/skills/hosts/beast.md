# Beast

[modules/hosts/beast/](../../../modules/hosts/beast/) is the operator's gaming desktop: an ASRock
Z690 board, an Intel 12th-gen CPU with its iGPU off in the firmware, and an NVIDIA card. It runs
the `desktop` role ([desktop skill](../desktop/SKILL.md)) and `remote-builds`, which sends every build to bastion with its own
`nix-build-ssh-key` and reads bastion's niks3 cache ([builder.nix](../../../modules/builder.nix)). It is an
operator machine like the thinkpad (`operatorNames` in
[opentofu.nix](../../../modules/opentofu.nix)), so it reaches the cache and the OpenTofu state.
The card runs NVIDIA's open kernel module, which can lag the newest kernel as ZFS does on bastion, so [kernel.nix](../../../modules/kernel.nix) boots nixpkgs' default LTS series (`linuxPackages`), which that module builds for; VRAM is preserved across suspend, since the idle timer
suspends the desktop; Steam comes from the `gaming` module ([gaming.nix](../../../modules/gaming.nix)),
its state under the preserved home, and the library on `/games` is added once in Steam's storage
settings.

## Disk, unlock and boot

The smaller NVMe is the `os` disk of [storage.nix](../../../modules/storage.nix), with the root
wiped at every boot. Limine is signed with beast's own keys (the `secure-boot` module,
[secure-boot.nix](../../../modules/secure-boot.nix)); the TPM2 token takes no PIN, accepted since
the desktop stays home, and Microsoft's CA is what the RTX 3070's option ROM needs
([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)). Its firmware's setup mode is under
Security > Secure Boot. The keys are carried across reinstalls but not backed up, since beast runs
no backups; losing them means making and enrolling new ones.

## Fans and lighting

[case.nix](../../../modules/hosts/beast/case.nix) loads `nct6775` for the board's Nuvoton NCT6798,
which exposes the fans and their PWM outputs. OpenRGB runs as a root server for the board's
Polychrome USB controller, the DRAM, the card and the AIO cooler; its SDK port answers without
authentication, so a loopback guard lets only root and `marcos` reach it, and its profiles stay in
`/var/lib/OpenRGB`.

The power profile is beast's one switch, set from the bar or by GameMode: `beast-mode` follows it,
running fan2go with the gaming curve and rainbow lighting under `performance`, and turning the
lights off and stopping fan2go under any other profile. On exit fan2go hands the channels back to
the firmware's automatic mode, so the firmware's own curve, set to silent, is the quiet mode and
also runs the fans at boot or whenever fan2go is down. The gaming curve follows the CPU package
temperature and drives the three connected channels alike, since which header feeds the AIO pump is
unknown, never below 38%.

## Network and wake

beast is wired: [hardware.nix](../../../modules/hosts/beast/hardware.nix) turns the Wi-Fi radio
off at every boot (the bar turns it back on until the next one), and NetworkManager arms
magic-packet Wake-on-LAN on the wired connection, so the UniFi console's Wake-on-LAN powers it on,
suspended or off. Waking from off also needs the firmware's PCIe power-on enabled
and its ErP / deep sleep disabled.

## Display

[display.nix](../../../modules/hosts/beast/display.nix) drives the Odyssey G93SC at 5120x1440 and
240 Hz over DisplayPort, which the thinkpad's HDMI cannot reach, so it overrides the 120 Hz default
of [odyssey.nix](../../../modules/odyssey.nix). HDR is always on, as on the thinkpad; VRR engages for
fullscreen windows and always for Steam games. The 10-bit render depth and the EDID color profile
mapping untagged SDR to sRGB apply whenever the panel runs SDR.

## Games drive

The larger NVMe holds the game library on LUKS and ext4 at `/games`, outside disko like bastion's
pools, so an install never formats it. `/etc/crypttab` opens it in stage 2 with the keyfile
`/persist/var/lib/luks/games.key`, which is in `fleet.carry`, so a reinstall keeps the library
readable; losing the keyfile loses the library, which Steam downloads again. Both mounts are
`nofail`: a missing drive or key leaves the desktop booting without `/games`.

Before the first install the keyfile goes into the directory `enroll` made, since `install`
refuses an identity that lacks a carried path:

```sh
install -d -m 700 ~/.config/sops/enroll/beast/persist/var/lib/luks
(umask 077; head -c 64 /dev/urandom > ~/.config/sops/enroll/beast/persist/var/lib/luks/games.key)
```

Once, after the first boot, format the drive; this wipes it:

```sh
sudo cryptsetup luksFormat --type luks2 --batch-mode --key-file /persist/var/lib/luks/games.key /dev/disk/by-id/nvme-eui.e8238fa6bf530001001b448b416db901
sudo systemctl start systemd-cryptsetup@games.service
sudo mkfs.ext4 -L games /dev/mapper/games
sudo systemctl start games.mount
sudo chown marcos:users /games
```

A reinstall follows [operating: deploy](../operating/deploy.md#install) and touches only the `os` disk. The NixOS installer is unsigned, so Secure Boot is turned off in the firmware first; the install signs Limine with the carried keys, Secure Boot goes back on, and the new LUKS header is sealed ([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)).
