# Inspiron

[modules/hosts/inspiron/](../../../modules/hosts/inspiron/) is Ian's Dell Inspiron 14 2-in-1 (AMD
Ryzen 5000, Barcelo graphics, AX210 Wi-Fi), used for Minecraft and mostly on AC. It runs the
`kid-desktop` module ([kid-desktop.nix](../../../modules/hosts/kid-desktop.nix)): greetd logs `ian` straight into a Pollen session once per boot (`initial_session`), since Pollen's own login manager has no automatic sign-in; should that session end, a text login shows, for the operator alone, and Ian's laptop waits for a reboot, since he has no password to type at it and greetd does not autologin twice, and his power menu offers no log out. The session is a plain desktop rather than the workstations' tiling one: Umbriel's stacking layout with its title bars, so every window floats at its own size and moves, maximizes and closes with the mouse, and Pollen Desktop, untouched by the workstations' theming, with a bar (launcher, clock, tray, Bluetooth, volume, brightness, battery, power menu) and a dock pinned to Brave, Steam, Minecraft, Godzilla and Luciole, the file manager. Ian's Umbriel config leaves out Umbriel's packaged `config.toml`, so none of its stock keybinds exist; only the launcher on `Mod`, `Alt+Tab`, `Alt+F4` and the media and brightness keys are bound, and touchpad swipes do nothing, so with no key, swipe or bar item reaching another workspace he stays on one. Pollen's power menu holds only shut down and reboot, which logind allows to the active local session without a password, and on a critical battery upower powers off too, as the disk has no swap to hibernate to; zram swap compresses memory instead, for Minecraft's heap. Minecraft and Godzilla are launcher entries for the OffPrism instances `fo` and `godzilla`, with Papirus' Minecraft icon and Godzilla: Reborn's logo; Steam is installed beside them with no session of its own. A polkit rule refuses every NetworkManager action to `ian`, so the session cannot join another network or change its connection, and NetworkManager manages only Wi-Fi, so a USB Ethernet dongle or a phone's USB tethering never comes up as an uplink around the Kids VLAN. That does not keep the laptop inside the Kids VLAN's content filter: the gateway blocks only plain DNS, so a browser or tool Ian downloads into his home and runs with its own DNS-over-HTTPS gets past it, a risk the operator accepted. The screen must never lock, since `ian` has no password to unlock it: `pollen-greeter`, the lock program, stays uninstalled, and without it Umbriel refuses every lock request, Pollen's Settings included; locking before sleep is off too. Left idle, the screen turns off after 10 minutes and the laptop suspends after 30, unless an app inhibits idle (a playing video, or a game built on SDL, which inhibits idle while its window is open) or, for suspend, a deploy is copying through `nix-daemon --stdio`, the same guard the workstations use; Pollen does not retry a skipped suspend. Minecraft does not inhibit idle, so one left open still blanks and suspends; played, its keyboard and mouse keep the timer reset, but a game played only on a controller and not built on SDL goes dark after 10 minutes. Brave Origin is the browser, with its own ad blocking and managed policies that turn off DNS-over-HTTPS, Tor windows and Brave VPN and refuse every extension, so neither it nor a proxy extension gets around the Kids VLAN's filter. `ian` pairs Bluetooth devices from Pollen's bar and opens USB drives in Luciole (udisks2 and gvfs), as `ian`, without root; logind gives the session its sound, screen and controllers, and `ian` stays out of the `input` group, which would let any program he runs read every keystroke; `ian` has no sudo, `marcos` and
`deploy` are the fleet's accounts, power-profiles-daemon sets the CPU's energy preference and Dell's `platform_profile` together, from Pollen's bar, starting each boot at balanced since its state is not preserved, and GameMode holds the performance profile while a game runs, and Bluetooth is on for a mouse or controller, paired from the bar or from an SSH session with `sudo bluetoothctl`.

## Minecraft

The Minecraft launcher entry starts the instance `fo` of [OffPrism](https://github.com/offprism/launcher), a Prism Launcher fork: the Fabulously Optimized modpack, fetched from
Modrinth and pinned by `packHash` with nix-minecraft's fetcher, minus e4mc, which would open a LAN
world to the internet, plus WorldEdit for pasting schematics
from `.minecraft/config/worldedit/schematics` in worlds with cheats on, Effortless Building, Immersive
Aircraft, Naturalist, Macaw's Furniture, Friends&Foes, and Mutant Monsters with
Puzzles Lib, the one library it needs that the pack lacks. It runs on the Temurin 25 JRE with a 4 to 6 GB heap, and the laptop carries only DejaVu and Noto Color Emoji, not nixpkgs' default font set. At every boot and deploy,
Home Manager (an activation step in [minecraft.nix](../../../modules/desktop/minecraft.nix), which the operator's `gaming` hosts share) links the pack's mods and resource packs into the instance read-only, writes
`mmc-pack.json` and the settings keys Nix declares into OffPrism's files while keeping the keys OffPrism
adds, and copies the pack's configs only where none exist, since the mods rewrite them. A bump
therefore moves the pack's mods, game and loader versions together on the next deploy, while each extra mod is
a pin of tack's `minecraft` group, frozen until `nix run .#tack -- update minecraft` moves it within that Minecraft version. To bump the pack: in [_minecraft.nix](../../../modules/desktop/_minecraft.nix), set `version` and `url` from Modrinth, the Minecraft and loader versions from
its index, the Minecraft version in the extra mods' pins ([pins.toml](../../../.tack/pins.toml)), then `nix run .#tack -- update minecraft`, and an
empty `packHash`, build, and paste the hash the build prints; the game's URL and hash and the loader's hash in [open-to-lan.nix](../../../pkgs/open-to-lan.nix) move the same way. Worlds in `.minecraft/saves` are
Ian's and no deploy touches them, but Minecraft upgrades a world when it opens it, and an upgraded
world no longer opens in the older version. The Microsoft sign-in is the one step by hand, and the
tokens OffPrism keeps in `accounts.json` stay out of Nix.

The Godzilla entry starts the OffPrism instance `godzilla`: Godzilla: Reborn, and Fossils and
Archeology: Revival's dinosaurs with the four libraries they need, on Forge for Minecraft 1.20.1, on
the Temurin 17 JRE with the same heap, since no kaiju mod is built for Fabric on `fo`'s Minecraft.
Its worlds are its own; `fo`'s do not open in it. Home Manager writes its settings and links its
mods the same way. A mod added to it must be a Forge 1.20.1 build; its mods are pins of the same
group, and the Forge version, set by hand, is OffPrism's recommended build for that Minecraft version.

### Playing together

Ian hosts: any world he opens is open to the operator until he leaves it, on the instance's port in
`fleet.minecraftPorts`. The Minecraft Online and Godzilla Online entries on the operator's
workstations join it and fail while no world is open. The idle suspend counts only Ian's
input, so a laptop he leaves for 30 minutes drops the guest, accepted since the operator plays only with him. `fo` opens worlds with a mod of our own
([OpenToLan.java](../../../assets/OpenToLan.java)), `godzilla` with a KubeJS script in
[minecraft.nix](../../../modules/desktop/minecraft.nix), since no mod does it for both games. Both
instances are the same on every host, so a bump deploys to inspiron and the workstations together or the
join is refused; a workstation publishes its own worlds too, but its firewall admits nobody.

Worlds open in offline mode, the operator's choice: whoever connects picks any name. What stands in for
the sign-in is the network: inspiron opens the ports on the tailnet alone, and the policy admits only
the operator's workstations. Offline mode derives a guest's id from the name, capitals included, so an
inventory belongs to that exact name. Guests may use commands, WorldEdit included, but on `fo` only in a
world whose own commands are on.

The worlds exist only in Ian's home, which no backup holds.

## Disk and boot

`storage`: a btrfs root on LUKS rolled back at every boot; Ian's home (his worlds, OffPrism's accounts, Steam,
Pollen's state), the paired Bluetooth devices and the screen brightness persist under `/persist` ([kid-desktop.nix](../../../modules/hosts/kid-desktop.nix)).
The radio switches do not: Wi-Fi is the only way in, so a reboot clears an airplane mode.
Writing a boot entry into this Dell's firmware variables froze the installer twice, so Limine installs to
the removable fallback path `\EFI\BOOT\BOOTX64.EFI` and never touches them; fwupd's UEFI capsule updates still write them, so a firmware update may freeze it the same way, the `shortcut:` in
[disko.nix](../../../modules/hosts/inspiron/disko.nix). Limine is
signed with inspiron's own keys and the TPM2 token takes no PIN, since a PIN would stop Ian's boot
([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)). Dell's firmware calls setup mode Secure
Boot > Expert Key Management: custom mode, delete all keys.

### Reinstall

`install` carries only the `fleet.carry` paths ([operating: deploy](../operating/deploy.md)), and no backup holds Ian's home, so it and the Bluetooth pairings are copied off the old
disk first, into an archive only the operator reads and outside the checkout, since it holds Ian's sign-ins, and the install runs only if the copy reads back; they are unpacked once on the new disk as `marcos`, then copied into place by reflink, which
shares the data on btrfs instead of doubling it, with the display manager stopped and Ian's session ended, since greetd logs `ian` straight in, and `home-manager-ian`
runs again so the restored instance takes the installed pack; the display manager and bluetooth start again even if a step failed. The local archive goes only once
all of that succeeded. The installer is unsigned, so Secure Boot is off for it and goes back on
before the TPM token is sealed, which would otherwise unlock under any loader ([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)). Boot the installer image with the old disk mounted read-only at `/mnt/old`; ROOT is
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
    sudo rm -rf /persist/home/marcos/restore && sudo systemctl restart home-manager-ian); s=$?; sudo systemctl start bluetooth display-manager; exit $s' &&
  rm ~/inspiron-keep.tar
ssh -t marcos@inspiron sudo systemctl reboot --firmware-setup
# turn Secure Boot on, then:
ssh marcos@inspiron sudo sbctl status
ssh -t marcos@inspiron sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-os-state
```

## Network

It joins MN-Kids on the Kids VLAN with its permanent MAC, which the UniFi project fixes to
192.168.20.2 as the client `Dino`, with the passphrase from `kids-wifi-psk`. Its tailnet tag,
`tag:kid`, admits SSH from the admin clients and reaches only bastion's caches and its own telemetry ports; the operator's workstations reach its Minecraft ports. It takes neither the
tailnet's DNS (`--accept-dns=false`) nor an exit node, since the tailnet's resolvers would bypass
the Kids VLAN's content filter.

## Builds

It never builds: `max-jobs` is 0 and it has no build machine, so `ian`, whom `allowed-users` admits to the Nix daemon because his Home Manager activation records its profile there, can fetch signed paths and add unsigned ones, which nothing trusts (paths he roots stay until he drops them, a limit on disk, not on trust), but cannot run a builder. `deploy` builds it on the deploying admin machine, whose `remote-builds` sends the build to bastion, and copies the closure over. Inspiron holds no builder key, which would let a compromised game write into bastion's trusted store.
