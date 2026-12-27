# Beast

[modules/hosts/beast/](../../../modules/hosts/beast/) is the operator's gaming desktop: an ASRock
Z690 board, an Intel 12th-gen CPU with its iGPU off in the firmware, and an NVIDIA card. It runs
the `desktop` role ([desktop skill](../desktop/SKILL.md)) and `remote-builds`, which sends every build to bastion with its own
`nix-build-ssh-key` and reads bastion's niks3 cache ([builder.nix](../../../modules/operating/builder.nix)). It is an
operator machine like the thinkpad (`fleet.operators` in
[opentofu.nix](../../../modules/opentofu.nix)), so it reaches the cache and the OpenTofu state.
The card runs NVIDIA's open kernel module, which can lag the newest kernel as ZFS does on bastion, so [kernel.nix](../../../modules/hosts/kernel.nix) boots the newest series only while the driver is not marked broken there, and the LTS series (`linuxPackages`) otherwise. nixpkgs marks the driver broken by hand, after a failed build is reported, unlike ZFS's range check, so a bump can still leave beast on a kernel its driver does not build for; CI does not build beast, so its build before a deploy is what catches that; VRAM is preserved across suspend, since the idle timer
suspends the desktop; Steam comes from the `gaming` module ([gaming.nix](../../../modules/desktop/gaming.nix)),
its state under the preserved home, and the library on `/games` is added once in Steam's storage
settings.

## Disk, unlock and boot

The smaller NVMe is the `os` disk of [storage.nix](../../../modules/hosts/storage.nix), with the root
wiped at every boot. Limine is signed with beast's own keys (the `secure-boot` module,
[secure-boot.nix](../../../modules/hosts/secure-boot.nix)); the TPM2 token takes no PIN, accepted since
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

fan2go ([fan2go.nix](../../../modules/hosts/fan2go.nix), which runs it from boot on the curves a host
gives `fleet.fan2go`) follows the CPU package temperature with one curve and drives the three
connected channels. The AIO pump is on `CPU_FAN2/WP`, whose channel the board does not name; fan2
and fan3 hold their own minimum speed below PWM 48, as a pump does, so both keep that floor, and
fan1, a fan that slows on down to PWM 24, keeps PWM 32. fan2go scales the curve's percentages
between each fan's `minPwm` and `maxPwm`, so its 0% is that floor, and with `neverStop` raises the
floor of a fan that reads 0 RPM. On exit
it hands the channels back to the firmware's automatic mode, set to silent, which runs the fans
whenever fan2go is down. OpenRGB loads its saved profile `off` at start (`startupProfile`), so the
lights stay off. A missing profile only logs `Profile not found or empty, nothing to load: off` and
leaves the lights as they were. The server runs without `$HOME`, so its configuration directory is
its working directory, and the profile is `/var/lib/OpenRGB/profiles/off.json`; the name is
case-sensitive. The profile is made once with the CLI, which saves it on the server through its
automatic local connection (with `--client` it would save under `~/.config/OpenRGB` instead). Every
device goes to mode Off except the ASUS ROG Strix LC cooler, which has no Off mode and goes dark on
Direct with colour `000000`; `-d` matches device names, so `dram` catches both sticks. The check
reads only the restarted server's log and waits up to two minutes for device detection:

```sh
openrgb -d dram -m off -d geforce -m off -d "steel legend" -m off -d "strix lc" -m direct -c 000000 --save-profile off
sudo systemctl restart openrgb && timeout 120 sh -c 'until journalctl -u openrgb -q \
  _SYSTEMD_INVOCATION_ID="$(systemctl show -p InvocationID --value openrgb)" |
  grep -qF "Profile loaded successfully"; do sleep 2; done' && echo loaded
```

## Network and wake

beast is wired and also joins `MN-Home` through the `wifi` module, without the
thinkpad's `school-wifi`, so it holds no college login; NetworkManager prefers the cable while both are up. The UniFi fixed
address and admin rights belong to the wired MAC, so Wi-Fi gets a plain DHCP lease. NetworkManager
arms magic-packet Wake-on-LAN on the wired connection
([hardware.nix](../../../modules/hosts/beast/hardware.nix)), so the UniFi console's Wake-on-LAN powers it on,
suspended or off. Waking from off also needs the firmware's PCIe power-on enabled
and its ErP / deep sleep disabled.

## Display

[display.nix](../../../modules/hosts/beast/display.nix) drives the Odyssey G93SC at 5120x1440 and
240 Hz over DisplayPort, which the thinkpad's HDMI cannot reach, so it overrides the 120 Hz default
of [odyssey.nix](../../../modules/desktop/odyssey.nix). HDR is always on, as on the thinkpad; VRR engages for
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
