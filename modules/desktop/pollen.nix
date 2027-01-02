{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager nixos;
in
{
  perSystem =
    { pkgs, ... }:
    {
      checks.pollen-today = pkgs.runCommand "pollen-today" { nativeBuildInputs = [ pkgs.luau ]; } ''
        sed -e '/^-- WIDGET$/{r ${../../assets/pollen-plugins/today/widget.luau}' -e 'd}' ${../../assets/pollen-today-test.luau} > test.luau
        luau test.luau
        touch "$out"
      '';
    };

  flake.modules.nixos.pollen =
    { pkgs, ... }:
    let
      pollen = inputs.pollen.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      programs.umbriel = {
        enable = true;
        package = pollen.umbriel;
        portalPackage = pollen.xdg-desktop-portal-umbriel;
      };
      environment.sessionVariables.NIXOS_OZONE_WL = "1";
      environment.systemPackages = [
        pollen.pollen-session
        pollen.pollen-desktop
        pollen.pollen-settings
        pollen.pollen-calc
        pollen.luciole
      ];
      systemd.packages = [ pollen.pollen-session ];
      xdg.portal = {
        configPackages = [ pollen.pollen-session ];
        extraPortals = [
          pollen.pollen-desktop
          pollen.luciole
        ];
      };
      services.accounts-daemon.enable = true;
    };

  flake.modules.nixos.desktop = {
    imports = [ nixos.pollen ];
    services = {
      oo7.enable = true;
      tailscale.extraSetFlags = [ "--operator=marcos" ];
    };
    systemd.services.accounts-daemon.serviceConfig.StateDirectoryMode = "0700";
    preservation.preserveAt."/persist".directories = [
      {
        directory = "/var/lib/AccountsService";
        mode = "0700";
      }
    ];
  };

  flake.modules.homeManager.pollen =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      toml = pkgs.formats.toml { };
      settings = description: {
        settings = lib.mkOption {
          inherit (toml) type;
          default = { };
          inherit description;
        };
      };
    in
    {
      options.programs = {
        pollen = settings "Pollen Desktop's `config.toml`. What its Settings app saves is kept apart and wins over it.";
        umbriel = settings "Umbriel's `config.toml`, which replaces the window settings packaged with Pollen.";
      };
      config.xdg.configFile = lib.genAttrs' [ "pollen" "umbriel" ] (
        name:
        lib.nameValuePair "${name}/config.toml" {
          source = toml.generate "${name}-config.toml" config.programs.${name}.settings;
        }
      );
    };

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      pollen = inputs.pollen.packages.${pkgs.stdenv.hostPlatform.system};
      onBattery = "${lib.getExe' osConfig.systemd.package "systemd-ac-power"} ||";
      umbriel = lib.getExe osConfig.programs.umbriel.package;
      building = "${lib.getExe' pkgs.procps "pgrep"} -f 'nix-daemon --[s]tdio' >/dev/null ||";
      suspend = "${building} ${lib.getExe' pollen.pollen-desktop "pollen-msg"} session-suspend";
      papirus = {
        dark = "Papirus-Dark";
        light = "Papirus";
      };
      colors_to_compare =
        map
          (match: {
            name = lib.head match;
            color = "#${lib.last match}";
          })
          (
            lib.filter builtins.isList (
              builtins.split "([a-z]+):([0-9a-f]{6})" (
                builtins.readFile "${inputs.noctalia-templates}/papirus-icons/colors"
              )
            )
          );
      folders =
        pkgs.runCommand "papirus-accents"
          {
            colors = map (entry: entry.name) colors_to_compare;
            themes = lib.attrValues papirus;
          }
          ''
            ${lib.getExe pkgs.python3} ${../../assets/papirus-folders.py} ${pkgs.papirus-icon-theme}/share/icons
          '';
      iconFile = "${config.xdg.cacheHome}/pollen/icon-theme";
      r4chl = inputs.r4chl-wallpapers;
      vyrx = inputs.vyrx-wallpapers;
      wallpapers = {
        ayu = map (file: "${vyrx}/others/${file}") [
          "astronaut.png"
          "car_on_mars.jpg"
          "a_landscape_of_mountains_and_a_sunset.png"
          "akane.jpg"
          "sunset-illustration.jpg"
        ];
        catppuccin = map (file: "${r4chl}/Catppuccin/${file}") [
          "Green_Energy.jpg"
          "JapaneseStreetView.jpg"
          "diliara-garifullina-AUVRWz03b2Q-unsplash.jpg"
          "freezydreamin-quS7YOKdiXA-unsplash.jpg"
          "jake-nebov-oTPtkma3bjw-unsplash.jpg"
          "piotr-chrobot-6oUsyeYXgTg-unsplash.jpg"
          "sunset_yosemite_valley_oleg_chursin.jpg"
          "tree_in_water_anaka_otago_ken_cheung.jpg"
        ];
        dracula = map (file: "${vyrx}/others/${file}") [
          "landscape2.jpg"
          "lakeside_sunset.png"
          "mountain_dragon_pink.jpg"
          "rebellious_tower.png"
        ];
        eldritch = map (file: "${vyrx}/others/${file}") [
          "Space-Nebula.png"
          "colorful-planets.jpg"
          "nord-street.png"
        ];
        everforest = map (file: "${r4chl}/Everforest/${file}") [
          "andre-benz-qi2hmCwlhcE-unsplash.jpg"
          "dan-otis-OYFHT4X5isg-unsplash.jpg"
          "florian-olivo-61R7g-mXxiM-unsplash.jpg"
          "florian-olivo-Xdtsflkdi0M-unsplash.jpg"
          "wallhaven-1j7d2w.jpg"
        ];
        gruvbox = map (file: "${vyrx}/gruvbox/${file}") [
          "a_bicycle_leaning_against_a_wall.jpg"
          "b-820.jpg"
          "dense-forest.jpg"
          "palms.png"
          "wallhaven_wypo96.jpg"
        ];
        kanagawa = map (file: "${r4chl}/Gruvbox (& Kanagawa)/${file}") [
          "darran-shen-XGWZTHwff08-unsplash.jpg"
          "george-dagerotip-uAbzbIphr4s-unsplash.jpg"
          "laro-agustina-6EejVqsD2VI-unsplash.jpg"
          "leif-niemczik-Gp8R_D5klig-unsplash.jpg"
          "pexels-evgeny-tchebotarev-2187605.jpg"
          "tianshu-liu-SBK40fdKbAg-unsplash.jpg"
          "yuya-yoshioka-0IvwihAQy5s-unsplash.jpg"
        ];
        noctalia = map (file: "${vyrx}/others/${file}") [
          "aamis.jpg"
          "patterns.jpg"
          "spaceship-start.jpg"
        ];
        nord = map (file: "${vyrx}/nord/${file}") [
          "a_blue_and_grey_background.png"
          "a_blue_and_white_dots.png"
          "a_blue_sky_over_a_mountain_range.png"
          "a_group_of_people_standing_at_a_bar.png"
          "a_group_of_pink_flowers.png"
          "a_red_sports_car_parked_in_a_garage.png"
        ];
        rose-pine = map (file: "${vyrx}/others/${file}") [
          "afternoon.jpg"
          "pastel-car.png"
          "pastel-city.png"
        ];
        tokyo-night = map (file: "${r4chl}/Tokyo Night/${file}") [
          "alex-knight-5-GNa303REg-unsplash.jpg"
          "freeman-zhou-plX7xeNb3Yo-unsplash.jpg"
          "ian-valerio-pPlJrcLvPvw-unsplash.jpg"
          "kevin-laminto-7PqRZK6rbaE-unsplash.jpg"
          "sora-sagano-FAFPHHh8lnc-unsplash.jpg"
        ];
      };
      mono = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
    in
    {
      imports = [ homeManager.pollen ];
      programs.pollen.settings = {
        shell = {
          session.actions =
            lib.imap1
              (index: action: {
                inherit action;
                shortcut = toString index;
              })
              [
                "lock"
                "logout"
                "lock_and_suspend"
                "reboot"
                "shutdown"
              ];
          launch_apps_as_systemd_services = true;
          clipboard_enabled = false;
          corner_radius_scale = 0.8;
          font = {
            family = config.gtk.font.name;
            monospace = mono;
          };
          launcher = {
            layout = "simple";
            compact = true;
            categories = false;
            show_app_origin_indicator = false;
          };
          material = {
            background_opacity = 0.78;
            shadow = false;
          };
          panel = {
            open_near_click_control_center = true;
            open_near_click_session = true;
            session_placement = "floating";
            floating_offset = 10;
            background_opacity = 0.85;
          };
        };
        bar = {
          order = [ "default" ];
          default = {
            margin_ends = 10;
            margin_edge = 10;
            thickness = 32;
            font = {
              family = mono;
              weight = 600;
            };
            radius = 10;
            widget_spacing = 8;
            empty_space.actions = {
              left = "panel-toggle launcher";
              scroll_up = "workspace-cycle previous";
              scroll_down = "workspace-cycle next";
            };
            start = [
              "dock"
              "active_window"
              "gap"
              "media"
            ];
            center = [
              "agenda"
              "clock"
            ];
            end = [
              "privacy"
              "awake"
              "screen_recorder"
              "tray"
              "gap"
              "network"
              "bluetooth"
              "volume"
              "battery"
              "notifications"
            ];
          };
        };
        widget = {
          gap = {
            type = "spacer";
            length = 12;
          };
          clock = {
            format = "%d %b %H:%M";
            tooltip_format = "%d %B %Y";
            anchor = true;
          };
          tray.drawer = true;
          volume = {
            show_label = true;
            peek = true;
          };
          battery.hide_when_full = true;
          dock = {
            group_by_workspace = true;
            workspace_group_capsule = false;
            workspace_label = "number";
          };
          active_window = {
            display = "text_only";
            max_length = 320;
            title_scroll = "on_hover";
          };
          media = {
            hide_when_no_media = true;
            hide_when_idle = true;
            hide_album_art = true;
            hide_artist = true;
            title_scroll = "on_hover";
            max_length = 180;
          };
          screen_recorder.hide_inactive = true;
          bluetooth.hide_when_no_connected_device = true;
          notifications.hide_when_no_unread = true;
          agenda.type = "marcos/agenda:bar";
          awake.type = "marcos/awake:bar";
        };
        audio.enable_sounds = false;
        location = {
          auto_locate = false;
          address = "Toronto, Canada";
        };
        calendar = {
          enabled = true;
          account.google = {
            type = "google";
            name = "Google";
          };
        };
        plugins = {
          auto_update = "none";
          # shortcut: Noctalia's tailscale, phone-connect, git_companion, screen-toolkit, nix-search and zed-provider plugins have no Pollen version, add each back once pollen-plugins has it or port it from pkgs/noctalia-plugins.nix in git history
          enabled = [
            "marcos/agenda"
            "marcos/awake"
            "marcos/today"
          ];
          source = [
            {
              name = "local";
              kind = "path";
              location = "${pkgs.runCommand "pollen-local-plugins" { } ''
                cp -r ${../../assets/pollen-plugins} "$out"
                chmod -R u+w "$out"
                cp -r ${inputs.noctalia-plugins}/modernclock/fonts "$out/today/fonts"
                test -f "$out/today/fonts/fn-octahedron-v11.otf"
                test -f "$out/today/fonts/Poppins.ttf"
              ''}";
            }
          ];
        };
        control_center.home_right = [
          "profile"
          "spacer"
          "tile:wifi"
          "tile:bluetooth"
          "tile:notification"
          "tile:caffeine"
          "tile:nightlight"
          "tile:dark_mode"
          "spacer"
          "volume"
          "microphone"
          "brightness"
          "spacer"
          "system"
        ];
        desktop_widgets.profile.default.widget = lib.concatMapAttrs (output: _: {
          "today-${lib.replaceStrings [ "." ] [ "" ] output}" = {
            type = "marcos/today:today";
            inherit output;
            anchor = "top_right";
            offset_x = 10;
            offset_y = 52;
            box_width = 760;
            box_height = 270;
            settings.background = false;
          };
        }) config.programs.umbriel.settings.output;
        nightlight = {
          enabled = true;
          temperature_night = 3400;
        };
        lockscreen.lock_before_suspend = true;
        idle.behavior = {
          lock = {
            enabled = true;
            timeout = 300;
          };
          screen-off = {
            enabled = true;
            timeout = 600;
            locked_timeout = 60;
          };
          suspend = {
            timeout = 900;
            action = "command";
            command = suspend;
          };
          battery-screen-off = {
            timeout = 180;
            action = "command";
            command = "${onBattery} ${umbriel} msg dpms-off";
            resume_command = "${umbriel} msg dpms-on";
          };
          battery-suspend = {
            timeout = 300;
            action = "command";
            command = "${onBattery} ${suspend}";
          };
        };
        notification = {
          border_color = "primary";
          border_width = 2;
          offset_x = 10;
          offset_y = 10;
        };
        osd.follow_focused_output = true;
        wallpaper = {
          default.path = "${../../assets/wallpaper.jpg}";
          # shortcut: picking a wallpaper leaves the palette as it was, since Pollen has no favourites, switch it from the image's folder name with a wallpaper_changed hook or once Pollen links the two
          directory = "${config.xdg.dataHome}/wallpapers";
          transition = [ "disc" ];
          transition_duration = 1000;
        };
        theme = {
          qt_color_scheme = "pollen-theme";
          qt_widget_style = "Fusion";
          templates = {
            builtin_ids = [
              "calculator"
              "gtk3"
              "gtk4"
              "luciole"
              "qt"
            ];
            enable_community_templates = false;
            user.icon-theme = {
              inherit colors_to_compare;
              compare_to = "{{colors.primary.default.hex}}";
              input_path_modes = lib.mapAttrs (
                mode: theme: pkgs.writeText "icon-theme-${mode}" "${theme}-{{closest_color}}"
              ) papirus;
              output_path = iconFile;
              post_hook = ''${lib.getExe pkgs.dconf} write /org/gnome/desktop/interface/icon-theme "'$(cat ${iconFile})'"'';
            };
          };
        };
      };
      home.packages = [
        pkgs.papirus-icon-theme
        folders
      ];
      gtk = {
        enable = true;
        theme = {
          package = pkgs.adw-gtk3;
          name = "adw-gtk3";
        };
      };
      xdg.configFile = {
        "pollen/palettes/Everforest.json".source = "${inputs.noctalia-palettes}/Everforest/Everforest.json";
        "gtk-3.0/gtk.css".text = ''@import url("pollen-theme.css");'';
        "gtk-4.0/gtk.css".text = ''
          @import url("file://${config.gtk.theme.package}/share/themes/${config.gtk.theme.name}/gtk-4.0/gtk.css");
          @import url("pollen-theme.css");
        '';
      };
      xdg.dataFile.applications = {
        recursive = true;
        source = pkgs.runCommand "hidden-launcher-entries" { } ''
          mkdir "$out"
          for entry in \
            ${osConfig.services.printing.package}/share/applications/cups.desktop \
            ${config.services.kdeconnect.package}/share/applications/org.kde.kdeconnect.nonplasma.desktop \
            ${config.programs.btop.package}/share/applications/btop.desktop \
            ${pkgs.neovim-unwrapped}/share/applications/org.neovim.nvim.desktop; do
            sed '/^\[Desktop Entry\]$/a NoDisplay=true' "$entry" > "$out/''${entry##*/}"
          done
        '';
      };
      xdg.dataFile.wallpapers.source = pkgs.runCommand "wallpapers" { } (
        lib.concatStrings (
          lib.mapAttrsToList (
            palette:
            lib.concatMapStrings (image: ''
              install -Dm444 -t "$out"/${palette} ${lib.escapeShellArg "${image}"}
            '')
          ) wallpapers
        )
      );
    };
}
