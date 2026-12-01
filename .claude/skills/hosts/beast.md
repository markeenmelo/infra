# Beast

[modules/hosts/beast/](../../../modules/hosts/beast/) is the operator's gaming desktop: an ASRock
Z690 board, an Intel 12th-gen CPU with its iGPU off in the firmware, and an NVIDIA card. It runs
the `desktop` role ([desktop skill](../desktop/SKILL.md)) and `remote-builds`, which sends every build to bastion with its own
`nix-build-ssh-key` and reads bastion's Harmonia and niks3 caches ([builder.nix](../../../modules/builder.nix)). It is an
operator machine like the thinkpad (`operatorNames` in
[opentofu.nix](../../../modules/opentofu.nix)), so it reaches the cache and the OpenTofu state.
The card runs NVIDIA's open kernel module, which can lag the newest kernel as ZFS does on bastion, so [kernel.nix](../../../modules/kernel.nix) boots the newest series that module builds for; VRAM is preserved across suspend, since the idle timer
suspends the desktop; Steam comes from the `gaming` module ([gaming.nix](../../../modules/gaming.nix)),
its state under the preserved home, and the library on `/games` is added once in Steam's storage
settings.

## Disk, unlock and boot

The smaller NVMe is the `os` disk of [storage.nix](../../../modules/storage.nix), with the root
wiped at every boot. Limine is signed with beast's own keys (the `secure-boot` module,
[secure-boot.nix](../../../modules/secure-boot.nix)). Once Secure Boot is on, LUKS opens with a
TPM2 token sealed to PCR 7 without a PIN, the passphrase kept as fallback, and asks for the
passphrase until then, since with Secure Boot off PCR 7 is the same for any loader. The keys are
enrolled with Microsoft's CA kept, which the RTX 3070's option ROM needs, so as on bastion PCR 7
also matches under a Microsoft-signed loader that does not measure what it boots, and a stolen box
can unseal the key; accepted over a TPM PIN, since the desktop stays home. The keys are carried
across reinstalls but not backed up, since beast runs no backups; losing them means making and
enrolling new ones.

Keys for a host that has none are made on it straight into the preserved path, before signing is
turned on; sbctl's landlock sandbox refuses any path but its own, hence the flag:

```sh
sudo nix shell nixpkgs#sbctl -c sbctl create-keys --disable-landlock -e /persist/var/lib/sbctl/keys -d /persist/var/lib/sbctl/GUID
```

The first deploy that turns signing on installs Limine before Preservation mounts
`/var/lib/sbctl`, and the installer reads the keys only there and ignores a failed `sbctl sign`,
so the keys are bound in by hand first and the signature is checked before the firmware enforces
it. Then the firmware is put in setup mode, the keys enrolled beside Microsoft's, Secure Boot turned
on, and the TPM sealed:

```sh
sudo mkdir -p /var/lib/sbctl && sudo mount --bind /persist/var/lib/sbctl /var/lib/sbctl
just deploy beast                         # from the operator's machine
sudo sbctl verify                         # BOOTX64.EFI signed; kernels are checked by hash instead
systemctl reboot --firmware-setup         # Security > Secure Boot: custom mode, reset to setup mode
sudo sbctl enroll-keys --microsoft
systemctl reboot --firmware-setup         # turn Secure Boot on
sudo sbctl status                         # Secure Boot enabled
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-os-state
```

A firmware update changes PCR 7, so LUKS asks for the passphrase again until the token is
resealed with the last command plus `--wipe-slot=tpm2`.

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
magic-packet Wake-on-LAN on the wired connection, so `nix run .#wake -- beast` powers it on from
the Home VLAN, suspended or off. Waking from off also needs the firmware's PCIe power-on enabled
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

A reinstall follows [operating: deploy](../operating/deploy.md#install) and touches only the `os` disk. The NixOS installer is unsigned, so Secure Boot is turned off in the firmware first; the install signs Limine with the carried keys, Secure Boot goes back on, and the new LUKS header is sealed with the `systemd-cryptenroll` line above.

## Local model

[llama.nix](../../../modules/llama.nix) runs llama.cpp's server through nixpkgs' module, for work
whose data may not go to a hosted model. It is built with CUDA from one pinned CUDA release, for the
card's compute capability alone, which [hardware.nix](../../../modules/hosts/beast/hardware.nix)
names beside the model's path; no public cache holds that build, so bastion compiles it at each
llama.cpp update.

A loaded model holds the VRAM the games need, so llama.cpp unloads it after ten idle minutes and
loads it again for the next request, which waits for the load; asleep, the server holds a few
megabytes and none of the card. It loads the model once at boot, so the card is taken for the
first ten minutes. `systemctl stop llama-cpp` frees the card at once and `systemctl start
llama-cpp` brings the server back; nothing else starts it, and after a crash it returns by itself
in five minutes. A request made while a game runs still loads the model, into whatever VRAM is free. A
systemd socket takes the requests on `fleet.llamaPort`, on loopback and on the tailnet address, and
on a Unix socket only the operator opens, which the workstations' jail binds ([guests: jail](../guests/jail.md)),
and passes them on; while the server is down, connections are closed. That proxy is the first
process to read what the agents guest sends: it runs as root with one capability, the one that
lets it open the server's socket, and no network family but Unix sockets. While the model file is
missing, or the games drive is, the server is skipped; after placing the file, `systemctl start llama-cpp`.

The model is one GGUF file at `/games/models/default.gguf`, outside the Nix store, which bastion's
cache would otherwise copy; the operator downloads it once and links that name to it. The server
serves one request at a time with the whole context: llama.cpp divides the context among its
parallel slots. How many layers go to the card is left to llama.cpp, which fits them to the free
VRAM and keeps the rest on the CPU. It speaks both the OpenAI and the Anthropic request formats, on a Unix socket only the proxy
reaches; systemd's address filter denies it every address, so it reaches nothing. On loopback a
`fleet.loopbackGuards` entry lets only the operator's processes connect, and on the tailnet the
policy admits the thinkpad and the agents guest ([main.tf](../../../opentofu/tailscale/main.tf)).
Those clients share one server, so a session whose prompts the agents guest must not influence
stops the tailnet side first.
The port asks for no credential and the server answers any web origin, so a page open in a
browser on beast or the thinkpad can run completions; its `/slots` endpoint, which would show such a page other
clients' prompts, and its web interface are off. It keeps no state worth preserving.
