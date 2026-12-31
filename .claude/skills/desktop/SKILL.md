---
name: desktop
description: "The Linux desktop role and the workstations' look: the role's modules (Home Manager, NetworkManager, PipeWire, Umbriel, Noctalia, printing, the desk monitor, Bitwarden as SSH agent, the phone link and calls, the confined Claude Code) and the Wi-Fi module a host imports beside it, idle, lid and power behaviour, and the rules every theme follows: the rounded, floating design, the palette Noctalia holds at runtime, fonts, spacing, borders, color roles, bars, notifications, and how an app is themed or hand-tuned. Use before touching modules/desktop/, a window manager, bar, terminal, editor or any app's appearance, or adding a desktop app."
---

# Desktop

The workstation runs Umbriel for windows and Noctalia for the bar. The design started from
Omarchy's and is now softer: rounded, gapped, under a floating bar, its
colors whatever palette Noctalia holds, on this stack instead of Hyprland.

## Theming

No color is fixed at build time: every app with a runtime takes Noctalia's palette, and nothing
else carries one. [theme.nix](../../../modules/desktop/theme.nix) holds what is not a color. A module reads the family from `fonts.fontconfig.defaultFonts`
(`osConfig` in Home Manager) and the application font from `gtk.font`, never a font literal, so a
font change reaches it; the lock screen's clock and the greeter are the exception (see Type). No output scale is set: a screen that needs larger text gets larger fonts,
set per app in its own module. The boot screens run before
Noctalia and before the disk unlocks, and Limine's config is enrolled in its signed binary, so none
follows the palette.

Noctalia holds the palette at runtime ([noctalia.nix](../../../modules/desktop/noctalia.nix)): one picked
in its wallpaper panel (`Mod + Shift + Space`) lasts until the next pick, kept in
`~/.local/state/noctalia/settings.toml`. Its mode (`noctalia msg theme-mode-set dark|light|auto`)
also sets the system color scheme. Its templates reach Umbriel
([umbriel.nix](../../../modules/desktop/umbriel.nix)), GTK, Qt and Luciole (noctalia.nix), Zed ([zed.nix](../../../modules/desktop/zed.nix)), Neovim
([neovim.nix](../../../modules/desktop/neovim.nix)), Zen ([zen.nix](../../../modules/desktop/zen.nix)) and MangoHud ([gaming.nix](../../../modules/desktop/gaming.nix)).
Each template writes its own file, which the app's Nix-managed config includes, so no template
script edits an app's config; MangoHud has no include, so its template writes the whole file. No
community template's `apply.sh` runs.

- No pin supplies code an app runs: Neovim runs its template as code, so that template is
  neovim.nix's own.
- Noctalia's own community downloads are off, since they are unpinned and may run scripts: a
  community template is read from the `noctalia-templates` pin as a user template.
- The command-line tools in [shell.nix](../../../modules/desktop/shell.nix) take the terminal's ANSI
  colors, and a tool added later does too, never a fixed palette.
- Websites follow the palette through ShellTint ([shelltint.nix](../../../modules/desktop/shelltint.nix)),
  live: its helper recolors the Catppuccin userstyles, which it downloads itself, as CSS only, and
  every site they cover is on. An app they lack gets its CSS variables mapped to palette roles in
  [shelltint-sites.mjs](../../../assets/shelltint-sites.mjs) and its address in shelltint.nix. Grafana
  has no variables, so its map is selectors: its charts, primary buttons and accents keep their own
  colors. Invidious uses Catppuccin's style, which pkgs/shelltint.nix points at our address. A map
  whose id Catppuccin also uses is skipped, so Homepage's extra, upstream's own sheet for its
  background, is `start`. Blackboard
  builds its styles in script, with fixed colors under class names several components share, so its
  rules invert (in dark mode) and tint the whole page instead of naming elements. Any other site follows only Noctalia's mode, if it has a dark mode of its own. Zen's policy blocks Dark
  Reader, since Firefox keeps an extension that merely leaves the policy.
- ShellTint's settings are seeded once: a profile that has run it keeps its own, so an address
  or the toolbar style (vivid) changed in shelltint.nix is also changed by hand in the extension's options.
- Zen's own interface recolors live too: ShellTint sends the palette as a Firefox theme, which
  needs `zen.theme.disable-lightweight` off, and shelltint.nix maps it onto the variables of the Zen
  sheet, reading only theme variables that neither Zen nor the sheet overrides. zen.nix moves the
  sheets' colors from `*` to `:root`, as a `*` rule also matches inside shadow trees and would pin the
  tabs to the palette Zen started with. Zen's `about:` pages change on its next start.

The apps used in the browser instead of a desktop app are the
list in [web-apps.nix](../../../modules/desktop/web-apps.nix): each is an essential in Zen,
and one with a `key` also opens in a new tab on it. Zen takes pins only while closed, on an activation, and keeps the
operator's own; one unpinned by hand returns at the next activation, and one dropped from the list stays until unpinned. Bookmarks sync through Floccus, force-installed in
Zen and set up by hand in each profile (its account holds a credential): "XBEL in WebDAV" on
OpenCloud (`https://cloud.DOMAIN/remote.php/webdav/`, the OpenCloud user and an app token, one
`bookmarks.xbel` shared by every profile). Vanadium has no sync or extensions; on the phone the
Floccus app reads the same file and opens links in it. Rexia ([rexia.nix](../../../modules/desktop/rexia.nix)) follows
Noctalia live; its `rexia-bind-port` polkit action is never read from the Home Manager profile, so binding a
privileged port is unavailable.

Rexia is the only terminal. It takes no folder to start in, so Luciole has no terminal set. Rex has a
tmux-style keymap behind `Ctrl a`, set in the `init.lua` of every host's server in [rex.nix](../../../modules/desktop/rex.nix), since Rexia's own
shortcuts take no arguments, so the keys follow whichever server Rexia attaches to. A running Rex
server reads a changed `init.lua` on `rex config reload`.

Every host the operator logs in to, and the agents guest, lingers `marcos` and runs its Rex server
([rex.nix](../../../modules/desktop/rex.nix)) from boot. Its unit unsets `__NIXOS_SET_ENVIRONMENT_DONE` and
`__HM_SESS_VARS_SOURCED`, which would keep Rex shells from adding the Home Manager profile to `PATH`; rex.nix puts Rex's SSH guard
in the system's SSH config, so the Home Manager one is off, and Rex in the system profile, whose terminal description
accounts without `marcos`'s profile, `claude-local` among them, need inside Rexia. Rexia on the workstations and Retty on the phone
reach another host's server over SSH alone, running `rex __internal dial-stdio` there as `marcos`. A server keeps only `~/.local/state/rex` of `marcos`'s home
across the rollback, a desktop the whole home.

Neovim ([neovim.nix](../../../modules/desktop/neovim.nix)) formats on save only through conform
with the formatter treefmt uses, never a language server's, and `mkForce` resets nixfmt's and
stylua's `args`, which nvf derives from the buffer's indent, so a save never fights `nix fmt`. Its
app name stays `nvim`, so Noctalia's template still writes into `~/.config/nvim`, and its process is
`.nvim-wrapped`, which the template's `SIGUSR1` targets.

Blackboard Sync ([blackboard-sync.nix](../../../modules/desktop/blackboard-sync.nix)) downloads the operator's Seneca course
files while its tray icon is signed in. Its first start is by hand from the launcher and picks the school and the
folder; from the next login its user service starts it, only on a workstation where that setup was done. It signs in through its own
browser window, which returns when the session expires, and keeps the cookies in that workstation's home. The
college forbids giving an AI tool the sign-in, so the app never runs on a guest, and the files stay out of Hermes's reach only in a folder outside OpenCloud, whose app token it holds ([guests: hermes](../guests/hermes.md#credentials)). Its setup asks api.ipify.org and an RDAP server for the network's
owner to guess the school, at every start.

KDE Connect ([phone.nix](../../../modules/desktop/phone.nix)) links the operator's phone with each workstation: notifications,
SMS, clipboard and ringing it. It is reachable over the tailnet alone, whose policy lets only the phone and the workstations use its
ports, though the daemon still announces the workstation's name on whatever network it joins. Since discovery does not cross Tailscale each side is told the other's IPv4 address by hand: the phone under
"Add devices by IP", the workstation in KDE Connect's `customDevices`, set over D-Bus. A paired phone and workstation can each act
on the other, SMS sign-in codes included, so no guest and no other host runs it. Android lets no app read the
clipboard in the background, so phone to workstation takes a tap on the phone. The bar's phone item is the pinned phone-connect plugin, patched to show only while
the phone is reachable; pairing starts from its panel (`noctalia msg panel-toggle icefish/phone-connect:details`).

Calls are the `phone-calls` module in the same file, on one workstation because the phone gives the call audio to a single
Bluetooth device. PipeWire acts as the phone's hands-free set by default, and Handset ([handset.nix](../../../pkgs/handset.nix))
answers through its telephony service. Leave `bluez5.telephony.provide-ofono` unset, whatever Handset's README says: it moves that
service to the system bus, where Handset does not look. PipeWire cannot hand a call's audio back, so that is done on the phone.

Home Manager's `base` ([shell.nix](../../../modules/desktop/shell.nix)): zsh with Tab completion, fzf, zoxide, Neovim and Rex,
reaches every host `marcos` logs in to through `operator-login`
([access.nix](../../../modules/operating/access.nix)), and the agents guest, which imports it itself. `tools`, beside it, adds Starship and the other command-line tools on the workstations and in the guest alone, so a server stays plain; only the `desktop` role adds `dev`
([git.nix](../../../modules/desktop/git.nix), [neovim.nix](../../../modules/desktop/neovim.nix)) and Zed
([zed.nix](../../../modules/desktop/zed.nix)). The prompt always shows the hostname, so a Rex or SSH session
names the machine it is on.

## Rules

- Surfaces: app windows are solid; the border color marks focus. Terminals, the file manager,
  the bar, notifications and Noctalia's panels are translucent and blurred, more so unfocused
  ([umbriel.nix](../../../modules/desktop/umbriel.nix), [noctalia.nix](../../../modules/desktop/noctalia.nix)). A
  window rule's opacity fades the text too, so a focused Luciole makes only its background translucent
  ([desktop.nix](../../../modules/desktop/desktop.nix)); unfocused, a light rule fades its text a little as well. Floating
  windows and Noctalia's popups and panels cast the stock drop shadow.
- Floating: only Bitwarden, its Zen extension's popped-out window and Zen's picture-in-picture
  float; every other window tiles ([umbriel.nix](../../../modules/desktop/umbriel.nix)). Picture-in-picture
  opens without taking focus from Zen. Both Bitwarden
  windows stay out of screenshots and screen sharing. Sizes are pixels,
  not fractions, because the outputs run from 1920 to 5120 wide.
- Screen sharing: an output darkens towards its corners while something captures it whole, a
  screenshot included; viewers do not see it.
- Dimming: Noctalia's floating panels, such as the launcher and the session menu, dim what is behind
  them; a panel attached to the bar does not, since the dim would cover the bar too.
- Launcher: Noctalia's, on `Mod + Space`
  ([umbriel.nix](../../../modules/desktop/umbriel.nix)). The pinned [launcher
  plugins](../../../pkgs/noctalia-plugins.nix) add `/zed`, `/nix` and `/ts` (`/ts exit` picks or
  clears the tailnet exit node); `/nix` searches public catalogs, so check its results against the
  fleet pins.
- Motion: a quick ease-out with no bounce; windows wipe in from the left and back out; a workspace switch slides for 200 ms to show
  its direction.
- Spacing: 10 px between windows and to the screen edge, the bar included.
- Column widths: `Mod + R` cycles a quarter, third, half and two thirds, `Mod + Shift + R` backwards,
  so a quarter, half and quarter fit across the Odyssey. `Mod + -` and `Mod + =` nudge the width by
  2% of the screen.
- Workspaces: none is named and no app is tied to one, so every window opens where it was called. Each
  output adds and removes its own, numbered by position. The key of the current workspace returns to
  the previous one.
- Keybinds: one key per action, only the arrows for focusing and moving windows (no `H/J/K/L`),
  `Mod` to focus or open and `Mod + Shift` to move or for the variant,
  with nothing of ours on `Ctrl` or `Alt` but `Alt + Tab`. Up and down carry on to the display
  above or below once the column ends. `Mod + L` locks, as does the session menu's `1`, `Mod + D` toggles
  do not disturb and `Mod + C` caffeine;
  the screen toolkit holds every capture beyond a region.
- Borders: 2 px, the palette's primary on the focused window and its surface variant on the others,
  which are also dimmed slightly. A window alone on its workspace has none.
- Rounding: 10 px on windows, the same as the gap, and Noctalia's `corner_radius_scale` brings its
  panels and notifications close to that. The lock screen's password field keeps Noctalia's
  `input_radius`, which the scale does not reach.
- Bar: top, floating 10 px from the screen edges, rounded like the windows,
  translucent and blurred, on every output, the
  Odyssey included. Status items are text or one monochrome Nerd Font glyph, no colored icons, no
  graphs; a third-party item that colors its text for no state is patched to the text color. The
  weather is on the desktop widget, not the bar.
- Brightness on the Odyssey: its desktop runs in HDR, where SDR windows take Umbriel's SDR white;
  [odyssey.nix](../../../modules/desktop/odyssey.nix) sets it below Umbriel's default to slow panel wear.
- Input on the Odyssey: `Mod + I` on either machine flips the screen between the thinkpad and beast. The
  codes in [odyssey.nix](../../../modules/desktop/odyssey.nix) follow the cables, so moving one changes them.
  `Mod + Shift + I` takes the Odyssey off this machine's desktop and back, its windows moving to
  another screen meanwhile. Without a signal the monitor goes to standby, and input does not wake it
  as it would after `dpms-off`. The key works while locked, since on beast the idle lock can engage
  with the only screen off.
- Workspace indicator: each workspace with windows shows its number, the one its `Mod` key takes,
  and one icon per app, clicked to focus it; the current number takes the accent, on the focused
  output only, and the focused app a dot. The number is the name Umbriel gives an unnamed workspace, so naming one replaces it. The focused window's title follows, without an icon.
- Launcher: no bar button; a click on empty bar opens it. The next event sits beside the
  clock, which stays centred whether or not there is one; it shows the date without the weekday.
- Tray: app icons sit in a drawer behind one button, since they are the only items whose look the
  apps decide.
- Grouping: a small gap between groups of related items, no capsules. An item shows only while it carries news; a steady "all fine" state stays in its
  tooltip.
- Bar items: [noctalia.nix](../../../modules/desktop/noctalia.nix) sets them and their order, with the
  [agenda](../../../assets/noctalia-plugins/agenda/widget.luau) and
  [awake](../../../assets/noctalia-plugins/awake/widget.luau) plugins. Awake shows a cup only while
  caffeine is on, read from logind's inhibitor list since Noctalia exposes no caffeine state, and a
  click turns it off. An item that holds more
  opens a `base01` popup next to it on click. The pinned screen-toolkit (OCR, colour picker, QR, measure, annotate,
  recording) opens on `Mod + Shift + S` and shows in the bar only while it records; its Share and
  Lens tools upload the capture to public file hosts and Google, so they are for captures that may
  leave the machine. The git item is the pinned git_companion in its Gitea mode, counting the
  forge's issues assigned to the operator and the pull requests the agents opened; a patch
  ([noctalia-git-companion-ci.patch](../../../assets/noctalia-git-companion-ci.patch)) adds each
  pull request's CI status, one call per pull request on every refresh. Its `gt` reads a Forgejo
  token kept in the Secret Service, stored once per workstation by `gt auth login --host
  https://git.DOMAIN`. The token holds only the read scopes `read:issue`, `read:repository` and
  `read:user`, since any process in the desktop session can use it.
- Desktop widgets: one, our [today](../../../assets/noctalia-plugins/today/widget.luau) plugin, in
  the top right of every declared output, on the same 10 px spacing as windows. Noctalia places
  widgets only from the top left, so each output's width comes from `fleet.outputWidths`
  ([umbriel.nix](../../../modules/desktop/umbriel.nix)), read from its `mode` or set beside an output
  without one, as the thinkpad's panel is. Notifications open over it. It shows the time, today's
  weather and the next three events within 36 hours, styled after the Modern Clock plugin: no
  card, centred letter-spaced capitals with a text shadow, an event under way brighter than the
  rest. Its width is fixed, wide enough for WEDNESDAY, so Noctalia's fit-to-box scale stays the
  same every day. It reads the weather from
  the cache Noctalia's own weather service writes
  (`~/.cache/noctalia/weather.json`, an undocumented format), so it makes no request of its own, and
  shows no weather line while that file is missing or unreadable. It stays out of screenshots and
  screen sharing ([umbriel.nix](../../../modules/desktop/umbriel.nix)), whose layer rule matches the
  widget's type. It shows on the Odyssey too, a deliberate exception to keeping static pixels off
  its OLED: windows usually cover it. Noctalia saves the whole layout to `settings.toml` on an
  output change or a drag, and that saved list replaces the declared widgets, so each Home Manager
  activation drops it as it does the favourites and the lock screen's saved widgets, and a drag lasts only until the next deploy.
- Volume, brightness and toggle popups show only on the focused output.
- Notifications: top right, `base01` background, a 2 px `base0D` border, or `base08` for critical
  ones.
- Lock screen: over the desktop at Noctalia's strongest blur, since the capture shows whatever was
  open. The blur is in pixels, so check a new display with large text open. A large light clock
  and the date sit centred above the password; their positions are percentages and
  their boxes pixels, which clear each other from 1000 px of height.
- Icons: Nerd Font glyphs in the text color; color only where it carries state. App icons
  are the one exception: they keep their own colors everywhere, since Noctalia's tint made them faint.

## Color roles

One accent: `base0D` (blue) marks focus, selection and the active item, and nothing decorative.
The base16 names are slots, not colors: each takes the current Noctalia palette's matching role
(the mapping in [neovim.nix](../../../modules/desktop/neovim.nix)).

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

Families in [theme.nix](../../../modules/desktop/theme.nix), which every app reads (see Theming), except the
bar's weight ([noctalia.nix](../../../modules/desktop/noctalia.nix)). Monospace is JetBrainsMono Nerd Font
Mono, the interface NotoSans Nerd Font Propo. No families beyond theme.nix's: nixpkgs' default font
set is off. The one exception is the today widget, which loads Modern Clock's FN Octahedron and
Poppins (OFL) from the `noctalia-plugins` pin into Noctalia alone. The lock screen's clock names the
interface family's Light face, since Noctalia draws clocks bold, and so does the whole greeter,
whose clock takes no font of its own.
Glyph icons come from the Nerd Font, never from a second icon font.

## Cursor, icons and wallpaper

- Cursor: `home.pointerCursor` in [theme.nix](../../../modules/desktop/theme.nix), which the greeter reads
  too.
- Icons: Papirus with the folder color closest to the accent
  ([folder themes](../../../assets/papirus-folders.py), [noctalia.nix](../../../modules/desktop/noctalia.nix));
  bar and status glyphs follow the Icons rule above.
- Wallpaper: [wallpaper.jpg](../../../assets/wallpaper.jpg) is the desktop default
  ([noctalia.nix](../../../modules/desktop/noctalia.nix)); one picked in the wallpaper panel stays until the
  next pick. The greeter follows the desktop: Noctalia syncs its wallpaper, palette and mode there on
  every change, and a wallpaper declared for the greeter would override the synced one.
  The favourites carry one palette each, so picking one switches the palette with it.
  They come from the frozen `wallpapers` tack group (r4chl and vyrx-dev repos), only images at least
  5120 px wide so the Odyssey never upscales. Favourites match by path, and each lands under its
  palette's folder, so one image may serve two palettes. Only the chosen files enter the closure,
  but the host that builds the desktop downloads both whole repos once. Everforest is the community
  palette read from the `noctalia-palettes` pin as a custom palette, so Noctalia downloads nothing
  unpinned. Starring a tile in the panel writes the whole favourite list to `settings.toml`, which
  then replaces the declared one, so each Home Manager activation drops that saved list and a star
  lasts only until the next deploy.

## Toolkits and sound

- GTK and Qt: both take Noctalia's colors and mode ([noctalia.nix](../../../modules/desktop/noctalia.nix)),
  never a second theme engine such as Kvantum. Only Noctalia writes the system color scheme, so an
  activation never resets it. qt6ct stays installed for the platform plugin that applies the
  colors; the template rewrites the config its settings app edits. Nothing installed uses Qt 5, so a Qt 5 app added
  later needs qt5ct beside it to follow the palette.
- Hidden from the launcher: that settings app, the terminal tools, CUPS' Manage Printing, KDE Connect's tray indicator and
  Noctalia's own entry
  ([noctalia.nix](../../../modules/desktop/noctalia.nix)), and GP Connect
  ([network.nix](../../../modules/hosts/thinkpad/network.nix)). They take `NoDisplay`, not `Hidden`,
  so each still opens its file types and GP Connect still receives the VPN's browser sign-in.
- Sound: no event or notification sounds; alerts are visual.
- System accent: where the OS has one, it is blue, matching `base0D`.

## The Linux desktop role

One file per concern, each setting its NixOS and Home Manager halves:
[desktop.nix](../../../modules/desktop/desktop.nix) (the base and the apps),
[umbriel.nix](../../../modules/desktop/umbriel.nix), [noctalia.nix](../../../modules/desktop/noctalia.nix),
[printing.nix](../../../modules/desktop/printing.nix), [odyssey.nix](../../../modules/desktop/odyssey.nix) (the desk
monitor), [phone.nix](../../../modules/desktop/phone.nix) (the phone) and [bitwarden.nix](../../../modules/desktop/bitwarden.nix) (the SSH agent). A host imports
[wifi.nix](../../../modules/desktop/wifi.nix) beside the role, so a host without it holds no Wi-Fi secrets (`school-wifi`, in the same file, is the thinkpad's alone),
and [gaming.nix](../../../modules/desktop/gaming.nix), which also gives `marcos` the Minecraft client
([minecraft.nix](../../../modules/desktop/minecraft.nix), described with [inspiron](../hosts/inspiron.md#minecraft)); the `kid-desktop` module (inspiron) imports only its
`steam` and `gamemode` modules, that client for `ian`, `umbriel` and `operator-login`, which brings `marcos`'s Rex server and
shell onto Ian's laptop.

The one coding agent on a workstation is `claude-local` ([claude-local.nix](../../../modules/desktop/claude-local.nix)), for what the
agents guest cannot reach: a phone on USB, the TVs over ADB, the UniFi gateway. Repository work stays in the guest. It asks for the
sudo password and runs Claude Code as its own account in a transient unit, so nothing it started outlives the session. That account
sees no home, and its firewall table admits the internet, the gateway's HTTPS and ADB on the IoT VLAN, nothing else private; the unit
requires `nftables.service`, so it does not run without that table.

- The unit hides `/run/tailscale`: tailscaled dials the tailnet for any local user who opens its socket, past the table, and
  `RuntimeDirectoryPreserve` keeps the directory, and so the mask, across a tailscaled restart. CUPS and the system bus are
  hidden for the same reason. A service added to the role that connects for whoever opens its socket joins them.
- Its ADB server runs as that account on a socket in its home. Never point it at one `marcos` runs: an ADB client can have the
  server open any connection (`adb reverse`), which would reach Bitwarden's SSH agent and the OpenTofu state.
- Its home goes at every reboot, with the ADB key, so each phone or TV asks again; only the Claude sign-in is kept.
- A phone that allows debugging hands over what its shell reaches, the tailnet through the phone included, which no rule here
  stops: turn USB debugging off afterwards.

Zed's agent panel serves the agents guest's agents,
opened as a remote project ([guests: agents](../guests/agents.md#access)). Zed lists only the
external agents `agent_servers` declares, none on the workstations, and its immutable settings keep
the agent registry from adding one; its own agent still runs on any provider signed in through its
keychain, so none stays signed in there.

- Keychron keyboards and mice open to the logged-in user through nixpkgs' QMK and Keychron udev
  rules, so the Keychron Launcher and VIA reach them over WebHID, which Zen lacks: run a Chromium for it with
  `nix run nixpkgs#ungoogled-chromium -- --user-data-dir="$(mktemp -d)" https://launcher.keychron.com`.
- PipeWire's Bluetooth outputs never suspend when idle: waking one drops the first seconds of sound.
- `programs.umbriel.settings` is layered over the pin's stock `config.toml` without its keybinds
  (tables merge by key, the last file wins), so only changes to stock are written. The keybinds are
  the stock ones minus a list we drop, plus ours: Umbriel's compiled-in binds apply only without any
  config file, so a key missing there is gone. `Mod + /` lists them all.
- Apps Noctalia launches run as their own systemd units, so a shell restart does not take them
  down. The `desktop-config-HOST` check fails on any key Umbriel's, Noctalia's or Luciole's validator rejects or
  warns about.
- Noctalia, Umbriel and its portal are nixpkgs' packages: they load the host's mesa drivers into
  their process, where the drivers bind to the process's glibc, wayland and libdrm, so a build from
  upstream's nixpkgs breaks login whenever its mesa trails ours.
- Umbriel brings its own Home Manager module, so a bump can change its options too.
- A game's `performance` hold ends when it exits, and the thinkpad's power-saver hold on battery
  ([hardware.nix](../../../modules/hosts/thinkpad/hardware.nix)) outranks it. The player is in the
  `gamemode` group, which GameMode's polkit rule requires.
- The tailnet client accepts bastion's subnet routes so the LANs stay reachable away from home;
  bastion does not advertise the Home LAN, so at home the laptop's own LAN stays on-link.
- oo7 serves the Secret Service, unlocked with the login password at the greeter (`pam_oo7`); on its
  first start it moves gnome-keyring's keyrings into `~/.local/share/keyrings/v1`.
- Idle suspend is skipped while the Nix daemon holds an `ssh-ng` connection (a remote build or a
  deploy); Noctalia does not retry it, so the host then stays awake until next used.
- Shutting the lid removes the built-in panel and suspends on battery only: on AC the idle timer
  does, since a monitor that sleeps drops off DRM and logind would read that as an undock. With no
  display left the idle lock still engages, so opening the lid shows the lock screen.
