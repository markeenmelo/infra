# Inspiron

[modules/hosts/inspiron/](../../../modules/hosts/inspiron/) is Ian's Dell Inspiron 14 2-in-1 (AMD
Ryzen 5000, Barcelo graphics, AX210 Wi-Fi), used for Minecraft and mostly on AC. It runs the
`kiosk` role ([kiosk.nix](../../../modules/kiosk.nix)), which powers it off at 13:00 and 20:00 every day, and on waking from a suspend that spanned either time: greetd logs `ian` straight into a full-screen chooser (Qt Quick in cage) with four large touch buttons: Minecraft (Prism in gamescope), Steam Big Picture (in gamescope, whose "switch to desktop" quits Steam through a `steamos-session-select` stub), KDE Plasma and Power off, which logind allows to the active local session without a password. Leaving any of the first three returns to the chooser. A polkit rule refuses every NetworkManager action to `ian`, so Plasma cannot join another network or change its connection, and NetworkManager manages only Wi-Fi, so a USB Ethernet dongle or a phone's USB tethering never comes up as an uplink around the Kids VLAN. That does not keep Plasma inside the Kids VLAN's content filter: the gateway blocks only plain DNS, so a browser or tool Ian downloads into his home and runs with DNS-over-HTTPS gets past it, a risk the operator accepted; and power-profiles-daemon, which Plasma would turn on, stays off so the governor holds. Plasma never locks the screen, by timer, on resume or by hand, since `ian` has no password to unlock it. Otherwise Plasma gives `ian` what any local desktop user gets: pairing Bluetooth devices, mounting USB drives and a terminal, all as `ian`, without root; `ian` has no sudo, `marcos` and
`deploy` are the fleet's accounts, the CPU governor stays on `performance`, and Bluetooth is on for a mouse or controller, paired from Plasma or from an SSH session with `sudo bluetoothctl`.

## Game Mode

The `game-mode` boot specialisation replaces the chooser with Jovian's SDDM autologin for Ian.
Steam starts in gamescope; Switch to Desktop selects Plasma. Minecraft is a non-Steam shortcut
for the same Prism instance `fo`, not another installation or a copy of his worlds. Sign in to
Steam once before expecting a per-account shortcut. Leave Steam closed for the next patcher run
if the account did not exist on first login. The default boot entry still runs the chooser; Ian's Home Manager, with that shortcut, runs in both entries, since his home is persisted and both must agree on what it links. The chooser's Steam tile shows the shortcut too.
Ian's NetworkManager denial runs before Jovian's active-user allow rule in either session.

## Minecraft

The Minecraft button launches the Prism instance `fo` straight away: the Fabulously Optimized modpack, fetched from
Modrinth and pinned by `packHash` with nix-minecraft's fetcher, minus e4mc, which would open a LAN
world to the internet. It runs on GraalVM CE with a 4 to 6 GB heap. At every boot and deploy,
`minecraft-instance` links the pack's mods and resource packs into the instance read-only, writes
`mmc-pack.json` and the settings keys Nix declares into Prism's files while keeping the keys Prism
adds, and copies the pack's configs only where none exist, since the mods rewrite them. A bump
therefore moves the mods, game and loader versions together on the next deploy. To bump: set
`version` and `url` from Modrinth, the Minecraft and loader versions from its index, and an empty
`packHash`, build, and paste the hash the build prints. The Microsoft sign-in is the one step by
hand, and the tokens Prism keeps in `accounts.json` stay out of Nix.

## Disk and boot

`storage`: a btrfs root on LUKS rolled back at every boot; Ian's home (his worlds, Prism's accounts, Steam,
Plasma's settings) and the paired Bluetooth devices persist under `/persist` ([kiosk.nix](../../../modules/kiosk.nix)).
Activation runs no Perl: `/etc` is an overlay and userborn writes the accounts, their files under
`/var/lib/nixos` ([host.nix](../../../modules/hosts/inspiron/host.nix)), as on the edge ([edge](edge.md)). Until inspiron is reinstalled onto this layout no deploy reaches it, the `shortcut:` in
[deploy.nix](../../../modules/deploy.nix); the reinstall needs none, since it carries the Secure Boot keys. Limine is
signed with inspiron's own keys (the `secure-boot` module), and LUKS opens with a TPM2 token sealed
to PCR 7 without a PIN, the passphrase kept as fallback, on the same terms as beast's: Microsoft's
CA stays enrolled so the firmware's own signed drivers still load, which also lets a stolen laptop
unseal the key under a Microsoft-signed loader; accepted, since a PIN would stop Ian's boot.

The keys sit under `/persist/var/lib/sbctl` and a reinstall carries them, so the firmware keeps
trusting the new install and only the TPM is sealed again, with the last command below. Made the
first time, they are bound in by hand before the first deploy that signs, as on beast ([beast](beast.md)). Dell's firmware calls setup mode Expert Key Management, under
Secure Boot:

```sh
sudo mkdir -p /persist/var/lib/sbctl /var/lib/sbctl && sudo mount --bind /persist/var/lib/sbctl /var/lib/sbctl
sudo nix shell nixpkgs#sbctl -c sbctl create-keys
just deploy inspiron                      # from the operator's machine
sudo sbctl verify                         # BOOTX64.EFI signed; kernels are checked by hash instead
systemctl reboot --firmware-setup         # Secure Boot > Expert Key Management: custom mode, delete all keys
sudo sbctl enroll-keys --microsoft
systemctl reboot --firmware-setup         # turn Secure Boot on
sudo sbctl status                         # Secure Boot enabled
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-os-state
```

A firmware update changes PCR 7; reseal with the last command plus `--wipe-slot=tpm2`.

### Reinstall

`install` carries only the `fleet.carry` paths (the SSH host key, Tailscale and the Secure Boot
keys), and no backup holds Ian's home, so it and the Bluetooth pairings are copied off the old
disk first, into an archive only the operator reads and outside the checkout, since it holds Ian's sign-ins, and the install runs only if the copy reads back; they are unpacked once on the new disk as `marcos`, then copied into place by reflink, which
shares the data on btrfs instead of doubling it, with greetd stopped and Ian's session ended, since greetd logs `ian` straight in, and `minecraft-instance`
runs again so the restored instance takes the installed pack; greetd and bluetooth start again even if a step failed. The local archive goes only once
all of that succeeded. Boot the installer image with the old disk mounted read-only; ROOT is
`/mnt/old` while the old disk holds the ext4 install and `/mnt/old/persist` once it runs this
layout:

```sh
(umask 077 && ssh root@ADDRESS tar -C ROOT -cf - home/ian var/lib/bluetooth > ~/inspiron-keep.tar) &&
  tar -tf ~/inspiron-keep.tar home/ian var/lib/bluetooth > /dev/null &&
  just install inspiron root@ADDRESS ROOT
ssh marcos@inspiron 'mkdir -m 700 /persist/home/marcos/restore && tar -C /persist/home/marcos/restore -xf -' < ~/inspiron-keep.tar &&
  ssh -t marcos@inspiron '(sudo systemctl stop greetd bluetooth && { sudo loginctl terminate-user ian || true; } && sleep 3 &&
    sudo cp -a --reflink=auto /persist/home/marcos/restore/home/ian/. /persist/home/ian/ &&
    sudo cp -a --reflink=auto /persist/home/marcos/restore/var/lib/bluetooth/. /persist/var/lib/bluetooth/ &&
    sudo chown -R ian:users /persist/home/ian && sudo chown -R root:root /persist/var/lib/bluetooth &&
    sudo rm -rf /persist/home/marcos/restore && sudo systemctl restart minecraft-instance); s=$?; sudo systemctl start bluetooth greetd; exit $s' &&
  rm ~/inspiron-keep.tar
ssh -t marcos@inspiron sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-os-state
```

## Network

It joins MN-Kids on the Kids VLAN with its permanent MAC, which the UniFi project fixes to
192.168.20.2 as the client `Dino`, with the passphrase from `kids-wifi-psk`. Its tailnet tag,
`tag:kid`, admits SSH from the admin clients and reaches only bastion's caches and its own telemetry ports. It takes neither the
tailnet's DNS (`--accept-dns=false`) nor an exit node, since the tailnet's resolvers would bypass
the Kids VLAN's content filter.

## Builds

It never builds: `max-jobs` is 0, so `deploy` builds it on the deploying admin machine, whose `remote-builds` sends the build to bastion, and copies the closure over. Inspiron holds no builder key, which would let a compromised game write into bastion's trusted store.
