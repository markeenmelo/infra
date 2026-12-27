---
name: hosts
description: "Each host's hardware, disks, boot and recovery: bastion (UGREEN NAS, LUKS with TPM2, Limine Secure Boot, the hand-made ZFS pools and declared mounts, snapshots, subnet routes, UPS, firmware), edge (Oracle Cloud Ampere instance, LUKS without TPM unlocked over SSH in the initrd, the unlock, wake and install apps), thinkpad (LUKS with TPM2 and PIN, Secure Boot, remote builds, reinstall), beast (gaming desktop, LUKS with TPM2, Secure Boot, the games drive outside disko), inspiron (Ian's Umbriel and Noctalia laptop, LUKS with TPM2, Secure Boot) and surface (Surface 3 tablet, LUKS with TPM2, Secure Boot). Use before touching modules/hosts/, any ZFS pool or dataset, Secure Boot or TPM enrollment, firmware, or rebooting, unlocking or reinstalling a host."
---

# Hosts

Read the file for the host you touch; each holds what its `modules/hosts/HOST/` files cannot say.
The host table and where each builds are in [README.md](../../../README.md#hosts).

| File | Host | Modules |
|---|---|---|
| [bastion.md](bastion.md) | Home server: NAS hardware, ZFS pools, TPM2 unlock, UPS | `modules/hosts/bastion/` |
| [edge.md](edge.md) | Oracle Cloud instance: initrd SSH unlock, wake, install | `modules/hosts/edge/`, `unlock.nix` |
| [thinkpad.md](thinkpad.md) | Operator laptop: disk, unlock, boot | `modules/hosts/thinkpad/` |
| [beast.md](beast.md) | Gaming desktop: disks, the games drive, unlock, install | `modules/hosts/beast/` |
| [inspiron.md](inspiron.md) | Ian's Minecraft laptop: disk, floating Umbriel session, Kids network | `modules/hosts/inspiron/`, `kid-desktop.nix` |
| [surface.md](surface.md) | Surface 3 tablet: power and display, unlock, IoT network | `modules/hosts/surface/` |

Every host runs `storage` ([storage.nix](../../../modules/hosts/storage.nix)), which `base` imports: a btrfs
root on LUKS, rolled back at every boot, with state preserved under `/persist`. Activation runs no
Perl: `/etc` is an overlay and userborn makes the accounts, their files under the preserved
`/var/lib/nixos`. Boot goes through nixos-init, so the initrd runs no activation script; the
activation scripts left run only on a live switch.

[fan2go.nix](../../../modules/hosts/fan2go.nix) runs fan2go on a host that imports it, from the sensors, curves and fans
the host gives `fleet.fan2go` in fan2go's YAML schema; the module owns the unit, its database and its
persistence. fan2go hands each channel back to the firmware on a clean exit, but not the PWM it
last wrote, which on the IT8613 is also the firmware curve's start value; so whenever fan2go stops
the unit writes back the PWM and the automatic mode it recorded before start, which differ by chip. Each
host's file says which fans it drives and why their floors sit where they do.

[fwupd.nix](../../../modules/hosts/fwupd.nix) runs fwupd on thinkpad, beast and inspiron, not edge, whose firmware is
Oracle's, nor surface, whose firmware only Windows Update carries, nor bastion, where LVFS covers no drive or BIOS, only Microsoft's Secure Boot entries, and fwupd would bring udisks and polkit. Bastion, thinkpad, beast, inspiron and surface boot Limine with their own Secure Boot keys (the `secure-boot` module, [secure-boot.nix](../../../modules/hosts/secure-boot.nix): signing on, sbctl, `/var/lib/sbctl` carried and preserved), so nixpkgs' Limine module signs fwupd's EFI
app with the sbctl keys (`fwupd-efi.service`) and has capsule updates boot it without shim, which
none of them has. A capsule update reflashes the firmware, after which the TPM may not unseal and LUKS asks for the passphrase; re-seal as below.
Of the boot path, only Limine's EFI binary is signed (fwupd's app, above, is signed too): the hash of its config is enrolled into it, and the config pins
each kernel and initrd by BLAKE2 hash, refusing to boot on a mismatch, so `sbctl verify` lists the
kernels as unsigned. When `sbctl enroll-keys` fails with "File is immutable" (the kernel's efivarfs guard on variables
that already exist), `chattr -i` the files it names first.

## Secure Boot and TPM enrollment

LUKS on these five opens with a TPM2 token sealed to PCR 7, the passphrase kept as fallback. With
Secure Boot off PCR 7 is the same for any loader, so the token is sealed only once it is on. The
keys are enrolled beside Microsoft's CA, which firmware drivers and option ROMs need; PCR 7 then
also matches under a Microsoft-signed loader that does not measure what it boots, so a stolen box
can unseal the key unless the token also takes a PIN (`--tpm2-with-pin=yes`). Each host's file
says which it chose.

The keys live in `/persist/var/lib/sbctl`, which `install` carries. A new host that starts with
signing on gets them in its identity directory before the install:

```sh
keys=~/.config/sops/enroll/HOST/persist/var/lib/sbctl
(umask 077 && mkdir "$keys")
nix run nixpkgs#sbctl -- --disable-landlock create-keys --export "$keys/keys" --database-path "$keys/GUID"
```

On a host already installed without it, the first deploy that turns
signing on installs Limine before Preservation mounts `/var/lib/sbctl`, and the installer reads the
keys only there and ignores a failed `sbctl sign`, so the keys are bound in by hand first and the
signature is checked before the firmware enforces it:

```sh
sudo mkdir -p /persist/var/lib/sbctl /var/lib/sbctl && sudo mount --bind /persist/var/lib/sbctl /var/lib/sbctl
sudo nix shell nixpkgs#sbctl -c sbctl create-keys   # only on a host that has none
nix run .#deploy -- HOST                  # from the operator's machine
sudo sbctl verify                         # BOOTX64.EFI signed; kernels are checked by hash instead
systemctl reboot --firmware-setup         # custom mode, reset to setup mode (menu named in the host's file)
sudo sbctl enroll-keys --microsoft
systemctl reboot --firmware-setup         # turn Secure Boot on
sudo sbctl status                         # Secure Boot enabled
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-os-state
```

A firmware update changes PCR 7: reseal with the last command plus `--wipe-slot=tpm2`. The NixOS
installer is unsigned, so a reinstall turns Secure Boot off, installs with the carried keys, turns
it back on and seals the new LUKS header with the last command.

`wake.nix` powers on edge through the Oracle API; bastion and beast wake by Wake-on-LAN from the UniFi
console (unifi.ui.com), which sends the packet from the gateway and so works away from home; the
command is in [operating: deploy](../operating/deploy.md).

What runs on a host lives elsewhere: bastion's apps in the [services skill](../services/SKILL.md),
its MicroVMs in the [guests skill](../guests/SKILL.md), the laptop's desktop role in the
[desktop skill](../desktop/SKILL.md), deploys and installs in the
[operating: deploy](../operating/deploy.md).
