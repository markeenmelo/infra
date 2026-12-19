---
name: desktop
description: "The Linux desktop role and the workstations' look: the role's modules (Home Manager, NetworkManager, PipeWire, Umbriel, Noctalia, printing, the desk monitor, Bitwarden as SSH agent) and the Wi-Fi module a host imports beside it, idle, lid and power behaviour, and the rules every theme follows: Omarchy-style design, the palette Noctalia holds at runtime, fonts, spacing, borders, color roles, bars, notifications, and how an app is themed or hand-tuned. Use before touching modules/{desktop,umbriel,noctalia,wifi,printing,odyssey,bitwarden,theme,gaming,zen,zed,ghostty,zellij,rex,rexia,neovim,shell,home,git}.nix, a window manager, bar, terminal, editor or any app's appearance, or adding a desktop app."
---

# Desktop

The workstation runs Umbriel for windows and Noctalia for the bar. The design follows **Omarchy**:
square and gapped, its colors whatever palette Noctalia holds, on this stack instead of Hyprland.

## Theming

No color is fixed at build time: every app with a runtime takes Noctalia's palette, and nothing
else carries one. [theme.nix](../../../modules/theme.nix) holds what is not a color: the font
packages and fontconfig's default families, the GTK font, the
cursor and FreeType's stem darkening, which thickens thin strokes in every app FreeType's auto-hinter draws (fontconfig's slight hinting sends TrueType fonts there) but Zed, whose text renderer is its own. A module that needs a font reads it from there, the family from
`fonts.fontconfig.defaultFonts` (`osConfig` in Home Manager) and the application font from `gtk.font`,
never a font literal, so a font change reaches it. No output scale is set, so a screen that needs larger text gets larger fonts instead, set per app: Ghostty, Zed (editor, interface and agent text) and Zen's Western-script pages, the language group its font families are set for, run about a quarter over their defaults in their own modules, and Paseo's app takes its font sizes from its Appearance settings on each device; every other app keeps its default size, and Zen's toolbars the GTK size, since Zen has no font-only setting for them. The boot screens run before Noctalia and before the disk
unlocks, and Limine's config is enrolled in its signed binary, so none follows the palette:
Plymouth shows NixOS's default `bgrt` theme, Limine and the console their defaults.

Noctalia holds the palette at runtime ([noctalia.nix](../../../modules/noctalia.nix)): it starts from
its own default, and a palette picked in its wallpaper panel
(`Mod + Ctrl + Space`), built-in, community or generated from the wallpaper, replaces it until
the next pick, which Noctalia keeps in `~/.local/state/noctalia/settings.toml`. Its mode (`noctalia msg
theme-mode-set dark|light|auto`) picks the palette's dark or light variant and the system color
scheme, which GTK, Qt, Zed and Zen follow. Its templates carry
the palette to Umbriel ([umbriel.nix](../../../modules/umbriel.nix)), GTK and Qt (noctalia.nix), Ghostty ([ghostty.nix](../../../modules/ghostty.nix)),
Zellij ([zellij.nix](../../../modules/zellij.nix)), Zed ([zed.nix](../../../modules/zed.nix)), Neovim ([neovim.nix](../../../modules/neovim.nix)), Zen ([zen.nix](../../../modules/zen.nix)), Vesktop
([desktop.nix](../../../modules/desktop.nix)) and MangoHud ([gaming.nix](../../../modules/gaming.nix)): each template writes its own file, which the app's Nix-managed config includes
(Umbriel's `include.optional`, `gtk.css`, qtct's `color_scheme_path`, Ghostty's and Zellij's `noctalia` themes, Zed's `Noctalia Dark` and `Noctalia Light`,
Neovim's `matugen` module, Zen's `userChrome.css` and `userContent.css` imports, Vesktop's `noctalia.css`), so no template script edits an app's config, except MangoHud's, which reads one file with no include, so its template writes that whole file from gaming.nix's settings;
none of the community templates' `apply.sh` runs. Neovim's template is neovim.nix's own, since Neovim runs it as code: no pin supplies code an app runs. It reloads on
the template's `SIGUSR1` and falls back to its own Everforest where no template ran; Zen and MangoHud take a switch on their next start, and Vesktop at once, since Vencord reloads a theme file that changes. Vesktop's template ([vesktop-noctalia.css](../../../assets/vesktop-noctalia.css)) is Stylix's Discord color theme with Noctalia's
color placeholders, kept with its license, since the community Discord templates import unpinned CSS from the web into the signed-in page. Telegram is the exception to an included file: its pinned template writes `~/.config/telegram-desktop/themes/noctalia.tdesktop-theme`, which Telegram reads only when imported through its theme settings, so a palette switch reaches it on the next import. Noctalia's own community downloads are off, since they are unpinned and may run scripts: a
community template is read from the `noctalia-templates` pin instead, as a user template. The command-line tools in [shell.nix](../../../modules/shell.nix) (fzf, starship, vivid, bat, delta, btop, fastfetch, lazygit, yazi) take the terminal's
ANSI colors, which Ghostty gets from Noctalia, and a tool added later does too, never a fixed palette. Yazi uses flat separators and its file icons take the text color. On the workstations, `fastfetch` shows a small NixOS logo and system summary on demand, and `p` in btop cycles the full view and two process layouts, one with CPU and the other with memory and network.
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

`Mod + Return` opens Ghostty. Helium, the Chromium browser from the `helium` pin (upstream's AppImage, [helium.nix](../../../pkgs/helium.nix)), opens from the launcher beside Zen and takes no palette. Its extensions and settings are Zen's where Chromium has them, as Chromium policies (`programs.chromium` in [desktop.nix](../../../modules/desktop.nix), the search engine in [searxng.nix](../../../modules/searxng.nix)), which the package binds into its sandbox's `/etc`; LibRedirect is not in the Chrome Web Store and stays out, and uBlock Origin is built into Helium. No policy sets Helium's own layout, so a Home Manager activation step merges the vertical layout and its frameless mode, both bars unpinned (Zen's compact mode, though Helium still shows them when the pointer reaches the window edge), into the `Default` profile's `Preferences`, with Helium's extension proxy (`helium.services.ext_proxy`), without which Helium skips every force-installed Web Store extension, skipping it while Helium runs, since Helium writes that file back on exit. Rexia, the GPUI Rex client from the `rexia` pin built against our nixpkgs, also opens from the launcher and follows Noctalia live through the template [rexia.nix](../../../modules/rexia.nix) registers; its package still ships the `rexia-bind-port` helper and polkit action, but from the Home Manager profile polkit never reads that action, so binding a privileged port is unavailable. Ghostty ([ghostty.nix](../../../modules/ghostty.nix)) is the plain terminal, with Zellij ([zellij.nix](../../../modules/zellij.nix)) for panes, which Ghostty runs as its command and no shell starts
(`enableZshIntegration` off). Zellij and Rex share one tmux-style keymap behind `Ctrl a` (Zellij's tmux mode; for Rex, the `init.lua` of every host's server in [rex.nix](../../../modules/rex.nix), since Rexia's own shortcuts take no arguments, so the keys follow whichever server Rexia attaches to): `v` and `-` split, `h j k l` focus, `H J K L` resize, `c n p` and `1`–`9` tabs, `Ctrl a` sends itself; `s` opens Session mode in Zellij but the session switcher in Rex, `[` opens Scroll mode in Zellij but copy mode in Rex, `P t r m` exist only in Zellij, and `(` and `)` (the previous and next session, as in tmux) only in Rex. A running server reads a changed `init.lua` on `rex config reload`. Every Ghostty window attaches to the one Zellij session `main`, creating it if it is gone, and closing a window only detaches from it; the compact bar uses plain separators and omits the session name and indicator for other sessions, and `Ctrl a s w` still opens the session manager. Ghostty includes the colors its template writes as an optional `config-file`, so a missing file
before the first palette pick fails neither Home Manager's `+validate-config` nor Ghostty's start; the template is the
repository's own since Noctalia's built-in one appends to Ghostty's config, and Ghostty reloads it on the template's `SIGUSR2`; Zellij takes the `noctalia`
theme the pinned community template writes, which a new session reads. Every host the operator logs in to, and the agents
guest, lingers `marcos` ([rex.nix](../../../modules/rex.nix)) and runs `marcos`'s Rex server, the Rex flake's Home Manager `services.rex` (`homeManager.rex`), started at boot so a Rex client finds it running. Its unit gains an `ExecCondition` that skips it while a server answers and unsets the session's `__NIXOS_SET_ENVIRONMENT_DONE` and `__HM_SESS_VARS_SOURCED`, which would keep Rex shells from adding the Home Manager profile to `PATH`; the flake's NixOS `sshGuard` already covers SSH, so the Home Manager one is off. A server keeps only `~/.local/state/rex` (Rex's sessions) of `marcos`'s home across the rollback, a desktop the whole home. The Rex flake's login server
([rex.nix](../../../modules/rex.nix)) hands that same server to the operator's untagged tailnet devices (PocketRex's own node on the phone) through Tailscale Serve on `fleet.rexPort`. Zed uses its built-in file icons. Its settings file is
immutable; its extensions, language servers, keymaps and remote servers (the agents guest) are declared in zed.nix, while the folders opened on a server are kept as Zed's recent projects, outside the settings file. Neovim is nvf's build (the `nvf` pin), its plugins, language servers and formatters declared in neovim.nix; it formats on save only through conform with the formatter treefmt uses for that language, never a language server's (`lsp_format = 'never'`), and `mkForce` resets nixfmt's and stylua's `args`, which nvf derives from the buffer's indent, to their defaults as treefmt runs them, so a save never fights `nix fmt`. Its app name stays `nvim`, so the user config Noctalia writes into is still `~/.config/nvim`, and its process is the wrapper's `.nvim-wrapped`, which the template's `SIGUSR1` targets. Home Manager's `base`
holds zsh, the prompt and the everyday command-line tools ([shell.nix](../../../modules/shell.nix),
[home.nix](../../../modules/home.nix)) and the Rex server; `dev` holds Git and its tools, devenv, direnv, yazi and Neovim
([shell.nix](../../../modules/shell.nix), [git.nix](../../../modules/git.nix),
[neovim.nix](../../../modules/neovim.nix)). Every host `marcos` logs in to gets `base` through
`operator-login` ([access.nix](../../../modules/access.nix)), with zsh as the login shell, and so does the agents guest; only the
`desktop` role (thinkpad, beast) adds `dev`. A host with `base` alone edits with plain Neovim, which `dev` turns off for nvf's,
and the prompt, one Starship line with where you are on the left (host, directory) and the context on the right (Git, nix shell, the last command's duration), which zsh's `TRANSIENT_RPROMPT` clears from past lines, always shows the hostname, so a Rex or SSH session names the machine it is on; Zed, a GUI app, is the desktop's ([zed.nix](../../../modules/zed.nix)).

## Rules

- **Surfaces:** app windows and the bar are solid; the border color marks focus. Terminals and the
  file manager let the wallpaper through, barely, and a little less while focused, as Omarchy does,
  and Umbriel blurs what shows through them ([umbriel.nix](../../../modules/umbriel.nix), its stock blur rules).
  Notifications and on-screen displays sit at 92% ([noctalia.nix](../../../modules/noctalia.nix)) and Noctalia's floating panels on its `soft` transparency, each blurred
  behind. Floating windows and Noctalia's popups and panels cast Umbriel's and Noctalia's stock drop shadow; the bar,
  flush with the screen edge, casts none, and tiled windows never shadow each other.
- **Floating:** Bitwarden and the Zen Bitwarden extension's popped-out window open floating at a fixed pixel size, and
  Zen's picture-in-picture opens pinned at 640×360 in the bottom-right corner; every other window tiles
  ([umbriel.nix](../../../modules/umbriel.nix)). Pixel sizes, not fractions, because the outputs run from 1920 to
  5120 wide.
- **Quick terminal:** `Mod + Shift + Return` shows or hides Umbriel's `terminal` scratchpad, a floating
  Ghostty on its own Zellij session `scratchpad`, launched when the pad is empty
  ([umbriel.nix](../../../modules/umbriel.nix)). Naming it drops Umbriel's implicit `default` pad, whose
  stock binds stay parked there. The Scratchpad Fade preset from the `noctalia-shaders` pin
  fades the terminal and its backdrop together on show and hide.
- **Launcher:** Noctalia's compact list with tinted icons and no category row, opened by `Mod + Space` or the bar's launcher button, on both workstations. Umbriel's stock tap on `Mod` is parked
  in [umbriel.nix](../../../modules/umbriel.nix) with the scratchpad binds.
  The pinned [launcher plugins](../../../pkgs/noctalia-plugins.nix) add `/zed` for recent
  local and SSH projects and `/nix` followed by at least two characters for package and option
  search. The provider opens Zed's database read-only. For multi-folder workspaces it opens
  the first path in lexicographic order with the workspace's SSH details. Nix Search indexes
  public catalogs through nix-search-tv on first use of the service. Check results against
  the fleet pins before using them.
- **Motion:** a quick ease-out with no bounce. Windows pop in from
  94% and pop out faster. Panel Glide fades and slides layer surfaces on show and hide.
  Workspace switches stay instant. [umbriel.nix](../../../modules/umbriel.nix) caps
  frames requested solely by effects at 30 per second.
- **Spacing:** 10 px between windows and to the screen edge (the bar's edge counts as the
  screen's). Ghostty padding 14 across and 12 down.
- **Column widths:** `Mod + Alt + 2/3/4` sets the focused column to a half, third or quarter, so a quarter, half and quarter fit across the Odyssey. `Mod + R` cycles all presets.
- **Borders:** 2 px around windows, the palette's primary on the focused one and its surface
  variant on the others. Accent Runner blends a moving highlight into the focused border
  without light spill. [Beast](../../../modules/hosts/beast/display.nix) uses it by default.
  The [ThinkPad's power service](../../../modules/hosts/thinkpad/hardware.nix) writes an optional
  Umbriel include under `/run` on AC and removes it on battery, restoring the static accent.
  Umbriel watches the resolved path, so the include is a regular file.
  `desktop-config-thinkpad-ac` validates the same config with that include present.
- **Rounding:** none: windows, bar items, buttons, notifications and popups are square (Noctalia's
  `corner_radius_scale = 0`). Only the lock screen's password field keeps a radius, Noctalia's 6 px `input_radius`, which the scale does not reach.
- **Bar:** top, 32 px tall, `base00`, monospace semibold, flush with the
  screen edges and square. Status items are text or one
  monochrome Nerd Font glyph each, no colored icons, no graphs; a third-party item that colors
  its text for no state is patched to the text color.
- **Grouping:** none: items sit flat on the bar, 8 px apart. An item shows only while it carries
  news (an event within two hours); a steady "all fine" state stays out of the bar and in its
  tooltip; only the CPU load always shows, as Omarchy's monitor does.
- **Bar items:** launcher, numbered workspaces, [agenda](../../../assets/noctalia-plugins/agenda/widget.luau)
  and the playing track on the left. The clock (`%A %H:%M`) sits alone in the center. Weather, tray,
  active captures, tailnet, connected Bluetooth, volume, network, CPU, battery and unread notifications
  sit on the right. [noctalia.nix](../../../modules/noctalia.nix) sets their order. Click the track
  to open media controls, or right-click to pause. With Bluetooth hidden, use `Mod + N` to connect. An item that holds more opens a
  `base01` popup next to it on click: the clock lists today's events, volume has a slider, and
  tailnet lists the exit nodes to switch to. The bar between items is a target too: a left click opens the launcher, scrolling
  steps through the workspaces and a right click opens the control center.
- **Notifications:** top right, `base01` background, a 2 px `base0D` border, or
  `base08` for critical ones.
- **Icons:** Nerd Font glyphs in the text color; color only where it carries state.

## Color roles

One accent: `base0D` (blue) marks focus, selection and the active item, and nothing decorative.
The base16 names are slots, not colors: each takes the current Noctalia palette's matching role
(the mapping in [vesktop-noctalia.css](../../../assets/vesktop-noctalia.css)).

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

Families in [theme.nix](../../../modules/theme.nix), which every app reads (see Theming), except the
bar's weight, which the bar's module sets ([noctalia.nix](../../../modules/noctalia.nix)); sizes are each
app's default but for those above:

| Use | Font |
|---|---|
| Terminals, editors, code | JetBrainsMono Nerd Font Mono |
| Application UI, desktop, popups | NotoSans Nerd Font Propo |
| Bar | JetBrainsMono Nerd Font Mono, semibold |
| Serif slots | Noto Serif |
| Emoji | Noto Color Emoji |

No other families: nixpkgs' default font set (CJK, Unifont, Liberation and the rest) is off. Glyph icons come from the Nerd Font, never from a second icon font.

## Cursor, icons and wallpaper

- **Cursor:** Bibata Modern Classic, 24 px, Home Manager's `home.pointerCursor` in
  [theme.nix](../../../modules/theme.nix), which the greeter reads too. Shake the pointer
  back and forth on one display for locator rings in the primary and secondary accents.
  The cursor shader can prevent direct scanout while active.
- **Icons:** Noctalia picks the closest Papirus folder color to the active primary accent from
  the pinned template's swatches. The [folder themes](../../../assets/papirus-folders.py) link
  to Papirus icons in the store and inherit Papirus-Dark or Papirus for everything else.
  [noctalia.nix](../../../modules/noctalia.nix) uses the same match for qtct and the GTK
  icon name in dconf. Bar and status glyphs stay Nerd Font.
- **Wallpaper:** [wallpaper.jpg](../../../assets/wallpaper.jpg) is the greeter and desktop default.
  Pick a theme with `Mod + Ctrl + Space`. For built-in, community and custom palettes,
  [noctalia.nix](../../../modules/noctalia.nix) matches the primary accent and light or dark mode
  to two images in `~/Pictures/wallpapers`. Keep the subject inside both the horizontal
  center strip on the Odyssey and the narrower center crop on the laptop. The same image fills
  all outputs. The user timer alternates the pair every 30 minutes. Changing palettes picks a
  different image even when two palettes share a pair. Wallpaper-generated palettes keep their
  source image.
  The accent template hook catches mode changes. The `colors_changed` hook also catches palette
  changes that leave the rendered accent unchanged. Both and the timer share a lock and remember
  the last selection under `~/.cache/noctalia`.
  Picking a default outside the pair pauses rotation. Changing palettes resumes it.
  Switching light or dark mode also resumes it for picks inside `~/Pictures/wallpapers`.
  A manual default outside that directory survives a mode switch.
  Per-monitor overrides alone do not change the default and a global rotation replaces them.
  Home Manager links the individual files in that one directory. A missing default from an old
  folder is replaced by the active pair, or by the mountains for a wallpaper-generated palette.
  The `omarchy-backgrounds` pin is frozen. After `nix run .#tack -- update omarchy-backgrounds`,
  check the curated filenames and framing again.
- **Lock screen:** a tinted, blurred wallpaper, with time and date in the upper left of each configured Umbriel output. Noctalia places the login box.

## Toolkits and sound

- **GTK and Qt:** GTK is adw-gtk3 with Noctalia's colors over it, light or dark with its mode
  ([noctalia.nix](../../../modules/noctalia.nix)), never a second theme engine such as Kvantum: Qt apps take qt5ct and qt6ct with the Fusion style
  and the palette Noctalia's Qt template writes (noctalia.nix), so they switch with it, light or
  dark. Only Noctalia writes the system color scheme, so an activation never resets it.
- **Sound:** no event or notification sounds; alerts are visual.
- **System accent:** where the OS has one, it is blue, matching
  `base0D`.

## The Linux desktop role

One file per concern, each setting its NixOS and Home Manager halves:
[desktop.nix](../../../modules/desktop.nix) (the base and the apps),
[umbriel.nix](../../../modules/umbriel.nix), [noctalia.nix](../../../modules/noctalia.nix) (bar,
launcher, notifications, lock, idle, polkit agent, greeter), [printing.nix](../../../modules/printing.nix),
[odyssey.nix](../../../modules/odyssey.nix) (the desk monitor) and
[bitwarden.nix](../../../modules/bitwarden.nix) (the SSH agent). No coding agent is installed on a workstation: Zed's agent panel serves the agents of the agents guest, opened as a remote project ([guests: agents](../guests/agents.md#access)). Zed lists only the external agents `agent_servers` declares, none on the workstations, and its immutable settings keep the agent registry from adding one; its own agent still runs on any provider signed in through its keychain, so none stays signed in there. A host imports
[wifi.nix](../../../modules/wifi.nix) beside the role (thinkpad and beast), so a host without it holds no Wi-Fi secrets,
and [gaming.nix](../../../modules/gaming.nix) (thinkpad, beast); the `kid-desktop` module (inspiron) imports only its
`steam` module and `umbriel`, the compositor and its Wayland default for Chromium apps that `desktop` also imports.

- Keychron keyboards and mice open to the logged-in user through nixpkgs' QMK and Keychron udev rules, so the Keychron Launcher and VIA reach them over WebHID in Helium.
- PipeWire's Bluetooth outputs never suspend when idle: waking one drops the first seconds of sound.
- `programs.umbriel.settings`, from Umbriel's own Home Manager module (its package is the NixOS one, nixpkgs'), is layered over Umbriel's packaged `config.toml` (tables merge by
  key, the last file wins), so only changes to stock are written; `Mod + /` lists the keybinds.
- Apps Noctalia launches run as their own systemd units, so a shell restart does not take them
  down. The `desktop-config-HOST` check fails on any key Umbriel's or Noctalia's validator rejects or
  warns about. Noctalia, Umbriel and its portal are nixpkgs' packages: they load the host's mesa drivers into their
  process (Umbriel through libgbm, Noctalia through libglvnd), where the drivers bind to the process's glibc, wayland
  and libdrm, so a build from upstream's nixpkgs breaks login whenever its mesa trails ours.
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
