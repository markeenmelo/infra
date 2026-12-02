# Inspiron

[modules/hosts/inspiron/](../../../modules/hosts/inspiron/) is Ian's Dell Inspiron 14 2-in-1 (AMD
Ryzen 5000, Barcelo graphics, AX210 Wi-Fi), used for Minecraft and mostly on AC. It runs the
`kiosk` role ([kiosk.nix](../../../modules/kiosk.nix)), which powers it off at 13:00 and 20:00 every day, and on waking from a suspend that spanned either time: Jovian logs `ian` straight into Steam Big Picture in Jovian's `gamescope-wayland` session (see [Steam session](#steam-session)); Steam's Switch to Desktop opens KDE Plasma, and its power menu powers off, which logind allows to the active local session without a password. Minecraft is a non-Steam shortcut his Home Manager's steam-config adds for the Prism instance `fo`, once he has signed in to Steam and while Steam is closed. A polkit rule refuses every NetworkManager action to `ian`, so Plasma cannot join another network or change its connection, and NetworkManager manages only Wi-Fi, so a USB Ethernet dongle or a phone's USB tethering never comes up as an uplink around the Kids VLAN. That does not keep Plasma inside the Kids VLAN's content filter: the gateway blocks only plain DNS, so a browser or tool Ian downloads into his home and runs with its own DNS-over-HTTPS gets past it, a risk the operator accepted; and power-profiles-daemon, which Plasma would turn on, stays off so the governor holds. Plasma never locks the screen, by timer, on resume or by hand, since `ian` has no password to unlock it. Plasma is bare: Plasma's optional apps are excluded except Dolphin and the on-screen keyboard, and Brave Origin is the browser, with its own ad blocking and managed policies that turn off DNS-over-HTTPS, Tor windows and Brave VPN, so it resolves and connects through the Kids VLAN's filter. Plasma still lets `ian` pair Bluetooth devices and mount USB drives, as `ian`, without root; `ian` has no sudo, `marcos` and
`deploy` are the fleet's accounts, the CPU governor stays on `performance`, and Bluetooth is on for a mouse or controller, paired from Plasma or from an SSH session with `sudo bluetoothctl`.

## Steam session

The session forces `services.upower.criticalPowerAction` to `PowerOff` rather than ignoring
critical battery outside Steam. Valve's helpers would let any user, even a remote one, run root
scripts such as formatting a device or a factory reset without a password; Jovian's Steam calls
them through its own `pkexec` stub, which never elevates, so a polkit rule denies every
`org.valve.policykit.` action, and the Steam Deck's setuid display-calibration wrapper is off. No
Steam Deck hardware profile is enabled.

Steam settings belong to Ian's Home Manager steam-config, not every local account. The session
waits for the patcher to finish: its service `Type` is forced to `oneshot` because upstream's
`exec` only orders process startup, not the shortcut write. A running Steam session is left alone;
changes wait for a later activation with Steam closed. No global Proton choice or launch options
are set.

## Minecraft

The Minecraft Steam shortcut launches the Prism instance `fo`: the Fabulously Optimized modpack, fetched from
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
Writing a boot entry into this Dell's firmware variables froze the installer twice, so Limine installs to
the removable fallback path `\EFI\BOOT\BOOTX64.EFI` and never touches them; fwupd's UEFI capsule updates still write them, so a firmware update may freeze it the same way, the `shortcut:` in
[disko.nix](../../../modules/hosts/inspiron/disko.nix). Limine is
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
nix run .#deploy -- inspiron              # from the operator's machine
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
shares the data on btrfs instead of doubling it, with the display manager stopped and Ian's session ended, since Jovian logs `ian` straight in, and `minecraft-instance`
runs again so the restored instance takes the installed pack; the display manager and bluetooth start again even if a step failed. The local archive goes only once
all of that succeeded. Boot the installer image with the old disk mounted read-only at `/mnt/old`; ROOT is
`/mnt/old/persist`:

```sh
(umask 077 && ssh root@ADDRESS tar -C ROOT -cf - home/ian var/lib/bluetooth > ~/inspiron-keep.tar) &&
  tar -tf ~/inspiron-keep.tar home/ian var/lib/bluetooth > /dev/null &&
  nix run .#install -- inspiron root@ADDRESS ROOT
ssh marcos@inspiron 'mkdir -m 700 /persist/home/marcos/restore && tar -C /persist/home/marcos/restore -xf -' < ~/inspiron-keep.tar &&
  ssh -t marcos@inspiron '(sudo systemctl stop display-manager bluetooth && { sudo loginctl terminate-user ian || true; } && sleep 3 &&
    sudo cp -a --reflink=auto /persist/home/marcos/restore/home/ian/. /persist/home/ian/ &&
    sudo cp -a --reflink=auto /persist/home/marcos/restore/var/lib/bluetooth/. /persist/var/lib/bluetooth/ &&
    sudo chown -R ian:users /persist/home/ian && sudo chown -R root:root /persist/var/lib/bluetooth &&
    sudo rm -rf /persist/home/marcos/restore && sudo systemctl restart minecraft-instance); s=$?; sudo systemctl start bluetooth display-manager; exit $s' &&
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

It never builds: `max-jobs` is 0 and it has no build machine, so `ian`, whom `allowed-users` admits to the Nix daemon because his Home Manager activation records its profile there, can fetch signed paths and add unsigned ones, which nothing trusts (paths he roots stay until he drops them, a limit on disk, not on trust), but cannot run a builder. `deploy` builds it on the deploying admin machine, whose `remote-builds` sends the build to bastion, and copies the closure over. Inspiron holds no builder key, which would let a compromised game write into bastion's trusted store.
