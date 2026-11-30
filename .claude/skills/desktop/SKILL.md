---
name: desktop
description: "The Linux desktop role and the workstations' look: the role's modules (Home Manager, NetworkManager, PipeWire, Umbriel, Noctalia, printing, the desk monitor, Bitwarden as SSH agent) and the Wi-Fi module a host imports beside it, idle, lid and power behaviour, and the rules every theme follows: Omarchy-style design, Everforest through Stylix, fonts, spacing, borders, color roles, bars, notifications, and how an app is themed or hand-tuned. Use before touching modules/{desktop,umbriel,noctalia,wifi,printing,odyssey,bitwarden,stylix,gaming}.nix, a window manager, bar, terminal, editor or any app's appearance, or adding a desktop app."
---

# Desktop

The workstation runs Umbriel for windows and Noctalia for the bar. The design follows **Omarchy**:
square, solid and gapped, Everforest throughout, on this stack instead of Hyprland.

## Theming

[stylix.nix](../../../modules/stylix.nix) sets the one scheme, Everforest dark medium (`everforest`,
whose base16 slots hold every role below as shipped, unlike `everforest-dark-medium`, which puts
the text in `base07`; muted, warm and low in blue, chosen to tire the eyes less), dark polarity, and the fonts;
every app that Stylix can theme takes its colors and fonts from it. An app is then hand-tuned in its own module to the rules below, reading `config.lib.stylix.colors`
(base16 names) and `config.stylix.fonts`, never a hex or font literal, so a scheme or font change
reaches it. An app Stylix cannot theme gets the same treatment by hand.

An app that ships its own Everforest uses it for syntax instead of Stylix's base16 colors, while
its fonts still come from Stylix: its target is disabled and the native theme is selected, with its
background and surfaces overridden from `base00`–`base02` so it sits on the same background as
the rest.
Only Neovim does (`everforest`, background `medium`, in [neovim.nix](../../../modules/neovim.nix));
Zed and bat, which ship no Everforest, take Stylix's.

Terminals and desktop chrome stay on Stylix. [zellij.nix](../../../modules/zellij.nix) takes Stylix's zellij theme with the
focused pane's border and the selected tab forced to `base0D` (`ribbon_selected.background`,
`frame_selected.base`), runs the compact layout without pane frames, keeps tmux mode on `C-a` (`v` and
`-` split, `H` `J` `K` `L` resize, `P`, `t`, `r`, `m` and `s` open the pane, tab, resize, move and session modes) and unbinds the stock Ctrl and Alt keys, so the shell and Neovim keep them, and Ghostty attaches to its session `main`, which zellij resurrects after a reboot. Zed's settings file is
immutable; its extensions, language servers and keymaps are declared in zed.nix.

## Rules

- **Surfaces:** solid, with no blur and no drop shadow: app windows, the bar, the launcher,
  notifications and popups alike; the border color marks focus. Only terminals and the file manager
  let the wallpaper through, barely, and a little less while focused, as Omarchy does
  ([umbriel.nix](../../../modules/umbriel.nix)). The lock screen's blurred wallpaper is the only blur.
- **Quick terminal:** none: Umbriel has no global-shortcuts portal for Ghostty's own, and
  its scratchpad is unused, the stock binds parked in [umbriel.nix](../../../modules/umbriel.nix).
- **Launcher:** `Mod + Space` or the bar's launcher button, on the Linux laptops only; Umbriel's stock tap on `Mod` is parked
  in [umbriel.nix](../../../modules/umbriel.nix) with the scratchpad binds.
- **Motion:** Omarchy's curves and timings, quick ease-out with no bounce: windows pop in from
  87% and pop out faster, and switching workspaces is instant
  ([umbriel.nix](../../../modules/umbriel.nix)).
- **Spacing:** 10 px between windows and to the screen edge (the bar's edge counts as the
  screen's). Terminal padding 10 px across, 8 px down.
- **Borders:** 2 px around windows; `base0D` on the focused one, `base02` on the others. Umbriel
  takes one color per border, so focus is a solid accent, not a gradient.
- **Rounding:** none: windows, bar items, buttons, notifications and popups are square (Noctalia's
  `corner_radius_scale = 0`). Only the lock screen's password field keeps a radius, Noctalia's 6 px `input_radius`, which the scale does not reach.
- **Bar:** top, 32 px tall, `base00`, monospace semibold at 13, flush with the
  screen edges and square. Status items are text or one
  monochrome Nerd Font glyph each, no colored icons, no graphs; a third-party item that colors
  its text for no state is patched to the text color.
- **Grouping:** none: items sit flat on the bar, 8 px apart. An item shows only while it carries
  news (an event within two hours); a steady "all fine" state stays out of the bar and in its
  tooltip; only the CPU load always shows, as Omarchy's monitor does.
- **Bar items:** on the left the launcher and the workspaces as plain numbers; in the center the
  clock (`%A %H:%M`), agenda and weather; on the right the tray, tailnet, bluetooth, volume,
  network, CPU (as text), battery and notifications. Noctalia holds them
  ([noctalia.nix](../../../modules/noctalia.nix)), the agenda through this repository's own plugin
  ([agenda](../../../modules/noctalia-plugins/agenda/widget.luau)). An item that holds
  more opens a `base01` popup next to
  it on click: the clock lists today's events, volume has a slider, and tailnet lists the exit
  nodes to switch to.
- **Notifications:** top right, `base01` background, a 2 px `base0D` border, or
  `base08` for critical ones.
- **Icons:** Nerd Font glyphs in the text color; color only where it carries state.

## Color roles

One accent: `base0D` (blue) marks focus, selection and the active item, and nothing decorative.

| Role | base16 |
|---|---|
| Background | `base00` |
| Raised surface (popups, notifications) | `base01` |
| Selection, inactive borders | `base02` |
| Muted text (comments, hints) | `base03` |
| Text | `base05` |
| Accent | `base0D` |
| Error, critical | `base08` |
| Warning | `base0A` |
| Success | `base0B` |

## Type

All set in Stylix, so every target agrees, except the bar's size and weight, which the bar's
module sets ([noctalia.nix](../../../modules/noctalia.nix)):

| Use | Font | Size |
|---|---|---|
| Terminals, editors, code | JetBrainsMono Nerd Font Mono | 14 |
| Application UI, desktop, popups | NotoSans Nerd Font Propo | 12 |
| Bar | JetBrainsMono Nerd Font Mono, semibold | 13 |
| Serif slots | Noto Serif | as the app asks |
| Emoji | Noto Color Emoji | as the text |

No other families. Glyph icons come from the Nerd Font, never from a second icon font.

## Cursor, icons and wallpaper

- **Cursor:** Bibata Modern Classic, 24 px, through Stylix on the Linux laptops.
- **Icons:** Papirus-Dark through Stylix for GTK and Qt apps on the Linux laptops; bar and
  status glyphs stay Nerd Font (see Rules).
- **Wallpaper:** [wallpaper.jpg](../../../modules/wallpaper.jpg), set as Stylix's `image`, which
  applies it. It is the only image in the look; nothing else is
  derived from it, since the colors come from Everforest, not from the picture.
- **Lock screen:** the wallpaper, blurred, with the clock in NotoSans Nerd Font Propo and the password field on a
  square `base01` panel.

## Toolkits and sound

- **GTK and Qt:** themed by Stylix (adw-gtk3 dark for GTK, Qt following it), never a second
  theme engine; dark mode is on everywhere it can be asked for.
- **Sound:** no event or notification sounds; alerts are visual.
- **System accent:** where the OS has one, it is blue, matching
  `base0D`.

## Game Mode

The `game-mode` boot specialisation in [gaming.nix](../../../modules/gaming.nix) adds Jovian's
`gamescope-wayland` session alongside Umbriel on beast and thinkpad. It keeps the normal greeter,
login and desktop default. On all three Steam hosts it forces
`services.upower.criticalPowerAction` to `PowerOff` rather than ignoring critical battery outside Steam: the desktop role's value on beast and the thinkpad, and on inspiron, which has no hibernation for upower's default `HybridSleep`, a hard power-off.
Valve's helpers would let any user, even a remote one, run root scripts such as formatting a device or a factory reset without a password; Jovian's Steam calls them through its own `pkexec` stub, which never elevates, so a polkit rule there denies every `org.valve.policykit.` action, and the Steam Deck's setuid display-calibration wrapper is off. No Steam Deck hardware profile is enabled.

Steam settings belong to the player's Home Manager `steam-config` module, not every local account.
Game Mode waits for the patcher to finish: its service `Type` is forced to `oneshot` because
upstream's `exec` only orders process startup, not the shortcut write. A running Steam session is
left alone; changes wait for a later activation with Steam closed. The module sets no global Proton
choice or launch options. For Ian's Minecraft entry see [Inspiron](../hosts/inspiron.md).

## The Linux desktop role

The role is one file per concern, each setting its NixOS and Home Manager halves: the base in
[desktop.nix](../../../modules/desktop.nix) (Home Manager as a NixOS module, NetworkManager,
Bluetooth, PipeWire (whose Bluetooth outputs never suspend when idle, since waking one drops the first seconds of sound), UPower, power-profiles-daemon for the bar's power profiles, the apps, Luciole
as the file manager), [umbriel.nix](../../../modules/umbriel.nix)
(the compositor session from nixpkgs' module, and `programs.umbriel.settings`, a config layered
over Umbriel's packaged `config.toml`: tables merge by key and the last file wins, so only changes
to stock are written; hosts and odyssey.nix add their outputs; `Mod + /` lists the keybinds),
[noctalia.nix](../../../modules/noctalia.nix) (bar, launcher, notifications, lock, idle, the polkit agent, the greeter,
whose output layout is derived from Umbriel's positions; apps it launches run as their own systemd
units, so a shell restart does not take them down; the `desktop-config-HOST` check fails on any
key either program's validator rejects or warns about). Noctalia and its greeter are nixpkgs' packages,
served by cache.nixos.org. Umbriel (which brings its portal) and Luciole come from noctalia-dev's own
flakes as tack pins, built against their own nixpkgs so `noctalia.cachix.org` serves them, each on its
`cachix` branch, the newest commit CI cached; nixpkgs
provides the NixOS and Home Manager modules Noctalia, its greeter and Umbriel plug into, while Luciole brings its own
Home Manager module, so a Luciole bump can change its options too,
[printing.nix](../../../modules/printing.nix) and
[odyssey.nix](../../../modules/odyssey.nix) (the desk monitor's mode and DDC brightness). Wi-Fi
profiles are their own `wifi` module ([wifi.nix](../../../modules/wifi.nix)), which a host
imports beside the role, so a wired desktop holds no Wi-Fi secrets; Steam with Proton-GE and protontricks, GameMode, MangoHud and the Umbriel rule for Steam games (tearing allowed, VRR always, pointer confined) are the `gaming` module ([gaming.nix](../../../modules/gaming.nix)), imported the same way by the thinkpad and beast; Steam alone is its `steam` module, which the kiosk role imports. A game launched with `gamemoderun mangohud %command%` holds the `performance` power profile while it runs (a `powerprofilesctl launch` hold in the user unit `gamemode-performance`), and power-profiles-daemon returns to the profile set before it when the game exits, so the thinkpad's AC and battery switching keeps its say; the player is in the `gamemode` group, which GameMode's polkit rule requires for its governor and kernel tweaks; MangoHud stays hidden until Shift_R+F12 and takes its colors and fonts from Stylix. The tailnet client accepts bastion's subnet routes
so the LANs stay reachable away from home; at home MN-Home is the Home LAN, which bastion does not
advertise, so the laptop's own LAN stays on-link and only the printer, on the IoT LAN, goes
through bastion. Bitwarden's desktop app is the SSH agent
(`~/.bitwarden-ssh-agent.sock`), started at login ([bitwarden.nix](../../../modules/bitwarden.nix)). oo7 serves the Secret Service that apps keep their passwords in, unlocked
with the login password at the greeter (`pam_oo7` on greetd, [noctalia.nix](../../../modules/noctalia.nix)); it moves gnome-keyring's keyrings
into `~/.local/share/keyrings/v1` on its first start.

Idle locks, turns the screen off and suspends on the timers in
[noctalia.nix](../../../modules/noctalia.nix), unless an app holds an idle inhibitor, as a browser
does while a video plays; on battery two earlier timers there turn the screen off and suspend
sooner. The idle suspend is skipped while the Nix daemon holds an `ssh-ng` connection (a build sent to bastion, or a deploy building on the host); Noctalia does not
retry it, so the host then stays awake until next used. On battery `power-profile-ac` holds
power-saver (a hold in the unit `power-saver-on-battery`, which outranks a game's performance hold) and caps the panel brightness, and on AC releases the hold and restores the brightness;
the battery charges to 90% and resumes at
85%. The btrfs scrub
([desktop.nix](../../../modules/desktop.nix)) starts on AC only. Shutting the lid removes the built-in panel from the desktop, docked or not, and windows move
to another display until it opens; undocked on AC that leaves no display until the lid opens or the
idle timer suspends, and the idle lock still engages with no output, so opening the lid shows the
lock screen. Shutting it suspends on
battery only: on AC the idle timer does, since a monitor that sleeps drops off DRM and logind would
read that as an undock.
