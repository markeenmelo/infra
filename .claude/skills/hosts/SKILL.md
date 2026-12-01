---
name: hosts
description: "Each host's hardware, disks, boot and recovery: bastion (UGREEN NAS, LUKS with TPM2, Limine Secure Boot, the hand-made ZFS pools and declared mounts, snapshots, subnet routes, UPS, firmware), edge (Oracle Cloud Ampere instance, LUKS without TPM unlocked over SSH in the initrd, the unlock, wake and install apps), thinkpad (LUKS with TPM2 and PIN, Secure Boot, remote builds, reinstall), beast (gaming desktop, LUKS with TPM2, Secure Boot, the games drive outside disko, the local model server) and inspiron (kiosk laptop, LUKS with TPM2, Secure Boot). Use before touching modules/hosts/, modules/{unlock,wake,fwupd,secure-boot,llama}.nix, any ZFS pool or dataset, Secure Boot or TPM enrollment, firmware, or rebooting, unlocking or reinstalling a host."
---

# Hosts

Read the file for the host you touch; each holds what its `modules/hosts/HOST/` files cannot say.
The host table and where each builds are in [README.md](../../../README.md#hosts).

| File | Host | Modules |
|---|---|---|
| [bastion.md](bastion.md) | Home server: NAS hardware, ZFS pools, TPM2 unlock, UPS | `modules/hosts/bastion/` |
| [edge.md](edge.md) | Oracle Cloud instance: initrd SSH unlock, wake, install | `modules/hosts/edge/`, `unlock.nix` |
| [thinkpad.md](thinkpad.md) | Operator laptop: disk, unlock, boot | `modules/hosts/thinkpad/` |
| [beast.md](beast.md) | Gaming desktop: disks, the games drive, unlock, install, the local model | `modules/hosts/beast/`, `modules/llama.nix` |
| [inspiron.md](inspiron.md) | Ian's Minecraft laptop: disk, kiosk session, Kids network | `modules/hosts/inspiron/`, `kiosk.nix` |

Every host runs `storage` ([storage.nix](../../../modules/storage.nix)), which `base` imports: a btrfs
root on LUKS, rolled back at every boot, with state preserved under `/persist`.

[fwupd.nix](../../../modules/fwupd.nix) runs fwupd on bastion, thinkpad, beast and inspiron, not edge, whose firmware is
Oracle's. Bastion, thinkpad, beast and inspiron boot Limine with their own Secure Boot keys (the `secure-boot` module, [secure-boot.nix](../../../modules/secure-boot.nix): signing on, sbctl, `/var/lib/sbctl` carried and preserved), so nixpkgs' Limine module signs fwupd's EFI
app with the sbctl keys (`fwupd-efi.service`) and has capsule updates boot it without shim, which
none of them has. A capsule update reflashes the firmware, after which the TPM may not unseal and LUKS asks for the passphrase; re-seal as in the host's file.
Of the boot path, only Limine's EFI binary is signed (fwupd's app, above, is signed too): the hash of its config is enrolled into it, and the config pins
each kernel and initrd by BLAKE2 hash, refusing to boot on a mismatch, so `sbctl verify` lists the
kernels as unsigned. When `sbctl enroll-keys` fails with "File is immutable" (the kernel's efivarfs guard on variables
that already exist), `chattr -i` the files it names first.

`wake.nix` powers on bastion and beast by Wake-on-LAN, from home only, and edge through the Oracle API; the
command is in [operating: deploy](../operating/deploy.md).

What runs on a host lives elsewhere: bastion's apps in the [services skill](../services/SKILL.md),
its MicroVMs in the [guests skill](../guests/SKILL.md), the laptop's desktop role in the
[desktop skill](../desktop/SKILL.md), deploys and installs in the
[operating: deploy](../operating/deploy.md).
