---
name: desktop
description: "The Linux desktop role and the workstations' look: the role's modules (Home Manager, NetworkManager, PipeWire, Umbriel, Noctalia, printing, the desk monitor, Bitwarden as SSH agent) and the Wi-Fi module a host imports beside it, idle, lid and power behaviour, and the rules every theme follows: Omarchy-style design, Everforest through Stylix, fonts, spacing, borders, color roles, bars, notifications, and how an app is themed or hand-tuned. Use before touching modules/{desktop,umbriel,noctalia,wifi,printing,odyssey,bitwarden,stylix,gaming,blackboard}.nix, a window manager, bar, terminal, editor or any app's appearance, or adding a desktop app."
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
Zed, which ships no Everforest, takes Stylix's.

Terminals and desktop chrome stay on Stylix. Ghostty starts [herdr](../../../modules/herdr.nix), the
multiplexer, whose `terminal` theme follows Ghostty's Stylix palette; its keys are in herdr.nix. Zed's settings file is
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
  ([agenda](../../../assets/noctalia-plugins/agenda/widget.luau)). An item that holds more opens a
  `base01` popup next to it on click: the clock lists today's events, volume has a slider, and
  tailnet lists the exit nodes to switch to.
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
- **Icons:** Papirus-Dark through Stylix for GTK apps on the Linux laptops; bar and
  status glyphs stay Nerd Font (see Rules).
- **Wallpaper:** [wallpaper.jpg](../../../assets/wallpaper.jpg), set as Stylix's `image`, which
  applies it. It is the only image in the look; nothing else is
  derived from it, since the colors come from Everforest, not from the picture.
- **Lock screen:** the wallpaper, blurred, with the clock in NotoSans Nerd Font Propo and the password field on a
  square `base01` panel.

## Toolkits and sound

- **GTK and Qt:** GTK is themed by Stylix (adw-gtk3 dark), never a second theme engine; Stylix's
  Qt target, which would bring Kvantum, is off; NixOS's `qt` module gives Qt apps the adwaita-dark style instead; dark mode is
  on everywhere it can be asked for.
- **Sound:** no event or notification sounds; alerts are visual.
- **System accent:** where the OS has one, it is blue, matching
  `base0D`.

## The Linux desktop role

One file per concern, each setting its NixOS and Home Manager halves:
[desktop.nix](../../../modules/desktop.nix) (the base and the apps),
[umbriel.nix](../../../modules/umbriel.nix), [noctalia.nix](../../../modules/noctalia.nix) (bar,
launcher, notifications, lock, idle, polkit agent, greeter), [printing.nix](../../../modules/printing.nix),
[odyssey.nix](../../../modules/odyssey.nix) (the desk monitor) and
[bitwarden.nix](../../../modules/bitwarden.nix) (the SSH agent). A host imports
[wifi.nix](../../../modules/wifi.nix) beside the role, so a wired desktop holds no Wi-Fi secrets,
and [gaming.nix](../../../modules/gaming.nix) (thinkpad, beast) and
[blackboard.nix](../../../modules/blackboard.nix) (thinkpad); the kiosk role imports only its
`steam` module.

- PipeWire's Bluetooth outputs never suspend when idle: waking one drops the first seconds of sound.
- `programs.umbriel.settings` is layered over Umbriel's packaged `config.toml` (tables merge by
  key, the last file wins), so only changes to stock are written; `Mod + /` lists the keybinds.
- Apps Noctalia launches run as their own systemd units, so a shell restart does not take them
  down. The `desktop-config-HOST` check fails on any key Umbriel's or Noctalia's validator rejects or
  warns about.
- Luciole brings its own Home Manager module, so a Luciole bump can change its options too.
- A game's `performance` hold ends when it exits, and the thinkpad's power-saver hold on battery
  ([hardware.nix](../../../modules/hosts/thinkpad/hardware.nix)) outranks it. The player is in the
  `gamemode` group, which GameMode's polkit rule requires.
- The tailnet client accepts bastion's subnet routes so the LANs stay reachable away from home;
  bastion does not advertise the Home LAN, so at home the laptop's own LAN stays on-link.
- oo7 serves the Secret Service, unlocked with the login password at the greeter (`pam_oo7`);
  on its first start it moves gnome-keyring's keyrings into `~/.local/share/keyrings/v1`.
- Idle suspend is skipped while the Nix daemon holds an `ssh-ng` connection (a build sent to
  bastion, or a deploy building on the host); Noctalia does not retry it, so the host then stays
  awake until next used.
- Shutting the lid removes the built-in panel, docked or not, and suspends on battery only: on AC
  the idle timer does, since a monitor that sleeps drops off DRM and logind would read that as an
  undock. With no display left the idle lock still engages, so opening the lid shows the lock screen.
- `blackboard-mcp` signs in to a Blackboard Learn Ultra site in a Chromium window and saves the
  session and a browser profile, which also holds the school's single sign-on, under
  `~/.blackboard-mcp`; `sync` downloads course PDFs to `~/BlackboardFiles`. The site is set in
  `~/.blackboard-mcp/config.json` (`base_url`), not here. It runs outside the agent jail, which
  reads the files with `agent --ro ~/BlackboardFiles` and never gets the session
  ([jail](../guests/jail.md)).
