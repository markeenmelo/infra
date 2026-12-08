---
name: desktop
description: "The Linux desktop role and the workstations' look: the role's modules (Home Manager, NetworkManager, PipeWire, Umbriel, Noctalia, printing, the desk monitor, Bitwarden as SSH agent) and the Wi-Fi module a host imports beside it, idle, lid and power behaviour, and the rules every theme follows: Omarchy-style design, the palette Noctalia switches at runtime from Stylix's Everforest, fonts, spacing, borders, color roles, bars, notifications, and how an app is themed or hand-tuned. Use before touching modules/{desktop,umbriel,noctalia,claude,wifi,printing,odyssey,bitwarden,stylix,gaming,zen,zed,herdr,herdr-core,rex,neovim,shell,home,git}.nix, a window manager, bar, terminal, editor or any app's appearance, or adding a desktop app."
---

# Desktop

The workstation runs Umbriel for windows and Noctalia for the bar. The design follows **Omarchy**:
square and gapped, starting from Everforest, on this stack instead of Hyprland.

## Theming

[stylix.nix](../../../modules/stylix.nix) sets the starting scheme, Everforest dark medium (`everforest`,
whose base16 slots hold every role below as shipped, unlike `everforest-dark-medium`, which puts
the text in `base07`; muted, warm and low in blue, chosen to tire the eyes less), dark polarity, the fonts
and cursor. Stylix applies only those, the boot screens (Plymouth, Limine, the console) and
the starting palette it hands Noctalia: its targets are off unless stylix.nix turns one on, and the
apps it sets fonts for (GTK, GNOME's dconf keys, Zed, Zen, Vesktop, MangoHud) have their colors off.
A module that needs a font, or a color at build time, reads `config.stylix.fonts` or
`config.lib.stylix.colors` (base16 names), never a hex or font literal, so a scheme or font change
reaches it.

Noctalia holds the palette at runtime ([noctalia.nix](../../../modules/noctalia.nix)): it starts from
the one Stylix hands it (`stylix`), and a palette picked in its wallpaper panel
(`Mod + Ctrl + Space`), built-in, community or generated from the wallpaper, replaces it until
the next pick, which Noctalia keeps in `~/.local/state/noctalia/settings.toml`. Its mode (`noctalia msg
theme-mode-set dark|light|auto`) picks the palette's dark or light variant and the system color
scheme, which GTK, Qt and Zed follow; the `stylix` palette has only a dark one. Its templates carry
the palette to Umbriel ([umbriel.nix](../../../modules/umbriel.nix)), GTK and Qt (noctalia.nix), Herdr
(herdr.nix), Zed ([zed.nix](../../../modules/zed.nix)), Neovim ([neovim.nix](../../../modules/neovim.nix)), Zen ([zen.nix](../../../modules/zen.nix)), Claude Code ([claude.nix](../../../modules/claude.nix)) and Vesktop
([desktop.nix](../../../modules/desktop.nix)): each template writes its own file, which the app's Nix-managed config includes
(Umbriel's `include.optional`, `gtk.css`, qtct's `color_scheme_path`, Herdr's `noctalia` theme, Zed's `Noctalia Dark` and `Noctalia Light`,
Neovim's `matugen` module, Claude Code's `Noctalia` theme, picked once in `/theme`, Zen's `userChrome.css` and `userContent.css` imports, Vesktop's `noctalia.css`), so no template script edits an app's config;
none of the community templates' `apply.sh` runs. Neovim's template is neovim.nix's own, since Neovim runs it as code: no pin supplies code an app runs. It reloads on
the template's `SIGUSR1` and falls back to Everforest where no template ran; Zen takes a switch on its next start. Vesktop's CSS is Stylix's Discord color theme rendered with Noctalia's
colors, since the community Discord templates import unpinned CSS from the web. Telegram is the exception to an included file: its pinned template writes `~/.config/telegram-desktop/themes/noctalia.tdesktop-theme`, which Telegram reads only when imported through its theme settings, so a palette switch reaches it on the next import. Noctalia's own community downloads are off, since they are unpinned and may run scripts: a
community template is read from the `noctalia-templates` pin instead, as a user template. MangoHud,
with no template, keeps its own colors; the command-line tools in [shell.nix](../../../modules/shell.nix) (fzf, starship, vivid, bat, delta, btop, lazygit, yazi) take the terminal's
ANSI colors, which Herdr gets from Noctalia, and a tool added later does too, never a fixed palette; yazi's file icons, whose colors are fixed in its preset, take the text color.
Websites follow only Noctalia's mode: Zen passes the system color scheme to sites with their own dark mode, and Dark Reader
([zen.nix](../../../modules/zen.nix)) darkens the rest. It takes no settings from policies, so its Automation is set to the system color
scheme once by hand, after which it is off in light mode. Nothing recolors pages from the palette: Pywalfox needs Zen's
Firefox themes, which it ignores by default and which the Zen sheets above override, and zen-wabi needs chrome JavaScript in
Zen's install and a Zen Boost per visited domain.

Spotify is Spicetify's build of it from the `spicetify-nix` pin ([desktop.nix](../../../modules/desktop.nix)), on Spicetify's default
theme with this repository's own extension ([spicetify-noctalia.js](../../../assets/spicetify-noctalia.js)), a Noctalia template that
sets Spicetify's color variables. The other extensions come from the pin's own sources, which each
`spicetify-nix` bump moves, so its diff is read as code that runs in the signed-in page; one that colors
the interface itself (from the cover, or its own palette) or animates it stays out. The build is in the store, so the extension's file in it is a link to the
one Noctalia renders under `~/.cache/noctalia/spicetify`, which the extension reads again every few seconds; no
`spicetify` command runs at runtime. Spotify so runs whatever script that file holds, in its signed-in
page: anything running as `marcos` can act as the Spotify session, as it already could by reading `~/.config/spotify`; the
extension adds no isolation beyond the user account.

An app that ships its own Everforest uses it for syntax instead of Stylix's base16 colors, while
its fonts still come from Stylix: its target stays off and the native theme is selected, with its
background and surfaces overridden from `base00`–`base02` so it sits on the same background as
the rest.
Only Neovim does (`everforest`, background `medium`, in [neovim.nix](../../../modules/neovim.nix)), and only where
Noctalia wrote no palette for it; Zed, which ships no Everforest, takes the palette.

The terminal is the Herdr desktop app ([herdr.nix](../../../modules/herdr.nix)), on
`Mod + Return`: Stylix has no target for it, so it takes the `noctalia` theme its template writes
and its fonts from herdr.nix, merged into its own `settings.json` at activation so the app can still write that file. Every host the
operator logs in to, and the agents guest, carries herdr-core and lingers `marcos`, so the app adds it as a machine over
SSH and its terminals outlive the connection. Those hosts also run `marcos`'s Rex server, a user unit started at boot because the Rex Rune client, from the `rex-rune` pin, only attaches to a running one, which it reaches over the same SSH by forwarding to its socket; the Rex flake's login server
([rex.nix](../../../modules/rex.nix)) hands that same server to the operator's untagged tailnet devices (PocketRex's own node on the phone) through Tailscale Serve on `fleet.rexPort`. Zed's settings file is
immutable; its extensions, language servers and keymaps are declared in zed.nix. Neovim is nvf's build (the `nvf` pin), its plugins, language servers and formatters declared in neovim.nix; it formats on save only through conform with the formatter treefmt uses for that language, never a language server's (`lsp_format = 'never'`), and `mkForce` resets nixfmt's and stylua's `args`, which nvf derives from the buffer's indent, to their defaults as treefmt runs them, so a save never fights `nix fmt`. Its app name stays `nvim`, so the user config Noctalia writes into is still `~/.config/nvim`, and its process is the wrapper's `.nvim-wrapped`, which the template's `SIGUSR1` targets. The shell, the
command-line tools, Git, Neovim and Zed are Home Manager's `base` ([shell.nix](../../../modules/shell.nix),
[home.nix](../../../modules/home.nix), [git.nix](../../../modules/git.nix),
[neovim.nix](../../../modules/neovim.nix), [zed.nix](../../../modules/zed.nix)), which every
workstation gets beside the desktop.

## Rules

- **Surfaces:** app windows and the bar are solid; the border color marks focus. Terminals and the
  file manager let the wallpaper through, barely, and a little less while focused, as Omarchy does,
  and Umbriel blurs what shows through them ([umbriel.nix](../../../modules/umbriel.nix), its stock blur rules).
  Notifications and on-screen displays sit at 92% (`stylix.opacity.popups` in
  [stylix.nix](../../../modules/stylix.nix)) and Noctalia's floating panels on its `soft` transparency, each blurred
  behind. Floating windows and Noctalia's popups and panels cast Umbriel's and Noctalia's stock drop shadow; the bar,
  flush with the screen edge, casts none, and tiled windows never shadow each other.
- **Quick terminal:** none: Umbriel's scratchpad is unused, the stock binds parked in
  [umbriel.nix](../../../modules/umbriel.nix).
- **Launcher:** `Mod + Space` or the bar's launcher button, on the Linux laptops only; Umbriel's stock tap on `Mod` is parked
  in [umbriel.nix](../../../modules/umbriel.nix) with the scratchpad binds.
- **Motion:** Omarchy's curves and timings, quick ease-out with no bounce: windows pop in from
  87% and pop out faster, and switching workspaces is instant
  ([umbriel.nix](../../../modules/umbriel.nix)).
- **Spacing:** 10 px between windows and to the screen edge (the bar's edge counts as the
  screen's). Terminal padding 10 px across, 8 px down.
- **Borders:** 2 px around windows; the palette's primary on the focused one, its surface variant
  (`base0D` and `base01` under Everforest) on the others, from Noctalia's Umbriel template. Umbriel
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
  clock (`%A %H:%M`), agenda and weather; on the right the Claude usage, tray, tailnet, bluetooth, volume,
  network, CPU (as text), battery and notifications. Noctalia holds them
  ([noctalia.nix](../../../modules/noctalia.nix)), the agenda through this repository's own plugin
  ([agenda](../../../assets/noctalia-plugins/agenda/widget.luau)). An item that holds more opens a
  `base01` popup next to it on click: the clock lists today's events, volume has a slider, and
  tailnet lists the exit nodes to switch to. The bar between items is a target too: a left click opens the launcher, scrolling
  steps through the workspaces and a right click opens the control center.
- **Notifications:** top right, `base01` background, a 2 px `base0D` border, or
  `base08` for critical ones.
- **Icons:** Nerd Font glyphs in the text color; color only where it carries state.

## Color roles

One accent: `base0D` (blue) marks focus, selection and the active item, and nothing decorative.
The base16 names are Everforest's, the starting palette; after a switch each role takes the
picked palette's matching color.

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
- **Icons:** Papirus-Dark, or Papirus in light mode, for GTK and Qt apps on the Linux laptops, switched with
  Noctalia's mode ([noctalia.nix](../../../modules/noctalia.nix)): its templates write the qtct configs and the icon
  name, which a hook writes to dconf, so Home Manager sets no icon theme; bar and status glyphs stay Nerd Font (see Rules).
- **Wallpaper:** [wallpaper.jpg](../../../assets/wallpaper.jpg), set as Stylix's `image`, which
  applies it, until another is picked in Noctalia's wallpaper panel (`Mod + Ctrl + Space`), which
  lists `~/Pictures`. Colors come from the picture only when a
  wallpaper-generated palette is picked there. Picking any other palette sets a random image from
  `~/Pictures/wallpapers/NAME/`, NAME being the palette's name as `noctalia msg color-scheme-get` prints it (`Gruvbox`,
  `Rosé Pine`, `stylix`), through the `colors_changed` hook in noctalia.nix. Noctalia fires that hook at login and on every light or dark switch too, so it acts only when the palette differs from the last one it saw
  (kept in `~/.cache/noctalia/palette`), and leaves the wallpaper alone when that folder is missing or already holds the current one. Every 30 minutes a user timer (`palette-wallpaper`) moves to another image of the same folder, only while the current wallpaper is from it, so a hand-picked one stays; Noctalia fades between wallpapers in 500 ms. The images stay out of this repository
  and the Nix store (a pin would put them in every closure and the cache); filling the folders is below.
- **Lock screen:** the wallpaper, blurred, with the clock in NotoSans Nerd Font Propo and the password field on a
  square `base01` panel.

A sparse clone of an unlicensed collection fills the folders, with links where a folder's name differs from the palette's:

```sh
git clone --filter=blob:none --sparse https://github.com/krishna4a6av/Wallpapers ~/Pictures/wallpapers
cd ~/Pictures/wallpapers
git sparse-checkout set Catppuccin Gruvbox Kanagawa Rosepine Everforest
ln -s Rosepine 'Rosé Pine'
ln -s Everforest stylix
```

## Toolkits and sound

- **GTK and Qt:** GTK is adw-gtk3 with Noctalia's colors over it, light or dark with its mode
  ([noctalia.nix](../../../modules/noctalia.nix)), never a second theme engine; Stylix's
  Qt target, which would bring Kvantum, is off: Qt apps take qt5ct and qt6ct with the Fusion style
  and the palette Noctalia's Qt template writes (noctalia.nix), so they switch with it, light or
  dark. Only Noctalia writes the system color scheme: Stylix's GNOME target keeps its fonts and
  cursor but not its polarity, so an activation does not put it back to dark.
- **Sound:** no event or notification sounds; alerts are visual.
- **System accent:** where the OS has one, it is blue, matching
  `base0D`.

## The Linux desktop role

One file per concern, each setting its NixOS and Home Manager halves:
[desktop.nix](../../../modules/desktop.nix) (the base and the apps),
[umbriel.nix](../../../modules/umbriel.nix), [noctalia.nix](../../../modules/noctalia.nix) (bar,
launcher, notifications, lock, idle, polkit agent, greeter), [printing.nix](../../../modules/printing.nix),
[odyssey.nix](../../../modules/odyssey.nix) (the desk monitor) and
[bitwarden.nix](../../../modules/bitwarden.nix) (the SSH agent). thinkpad and beast also import `claude` ([claude.nix](../../../modules/claude.nix)): Claude Code in a jail, signed in with the operator's account (`/login`), the same jail behind Zed's `Claude Code` agent, and the bar's Claude usage item; the module's `shortcut:` comments name what the jail still reaches and the code an agent can plant in its project for the operator's tools to run. A host imports
[wifi.nix](../../../modules/wifi.nix) beside the role, so a wired desktop holds no Wi-Fi secrets,
and [gaming.nix](../../../modules/gaming.nix) (thinkpad, beast); the `kid-desktop` module (inspiron) imports only its
`steam` module.

- PipeWire's Bluetooth outputs never suspend when idle: waking one drops the first seconds of sound.
- `programs.umbriel.settings`, from Umbriel's own Home Manager module (its package stays the NixOS one), is layered over Umbriel's packaged `config.toml` (tables merge by
  key, the last file wins), so only changes to stock are written; `Mod + /` lists the keybinds.
- Apps Noctalia launches run as their own systemd units, so a shell restart does not take them
  down. The `desktop-config-HOST` check fails on any key Umbriel's or Noctalia's validator rejects or
  warns about.
- Umbriel and Luciole bring their own Home Manager modules, so a bump can change their options too.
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
