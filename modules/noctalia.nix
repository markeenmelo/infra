{ inputs, ... }:
{
  flake.modules.nixos.desktop =
    {
      config,
      lib,
      ...
    }:
    let
      outputs = config.home-manager.users.marcos.programs.umbriel.settings.output;
      placed = lib.filterAttrs (_: output: output ? position) outputs;
      shift =
        axis: -(lib.foldl' lib.min 0 (lib.mapAttrsToList (_: o: lib.elemAt o.position axis) placed));
      entries =
        attrs: f:
        lib.concatStringsSep "; " (lib.mapAttrsToList (name: output: "${name}:${f output}") attrs);
    in
    {
      qt = {
        enable = true;
        platformTheme = "qt5ct";
      };
      services = {
        displayManager.noctalia-greeter = {
          enable = true;
          settings = {
            session.default = "Umbriel";
            user.default = "marcos";
            appearance = {
              wallpaper = {
                path = "${../assets/wallpaper.jpg}";
                fill_mode = "crop";
              };
              font_family = lib.head config.fonts.fontconfig.defaultFonts.sansSerif;
              hide_logo = true;
              scheme_selector_position = "hidden";
            };
            clock = {
              time_format = "{:%H:%M}";
              date_format = "%a %d %b";
            };
            output = {
              layout = entries placed (
                output:
                "${toString (lib.elemAt output.position 0 + shift 0)},${
                  toString (lib.elemAt output.position 1 + shift 1)
                }"
              );
            };
            idle.timeout = 60;
            keyboard.numlock = true;
          };
          cursorTheme = { inherit (config.home-manager.users.marcos.home.pointerCursor) package name; };
          passwordlessSyncUsers = [ "marcos" ];
        };
        oo7.enable = true;
        tailscale.extraSetFlags = [ "--operator=marcos" ];
      };
      security.pam.services.greetd.oo7.enable = true;
      systemd.services.accounts-daemon.serviceConfig.StateDirectoryMode = "0700";
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/AccountsService";
          mode = "0700";
        }
        {
          directory = "/var/lib/noctalia-greeter";
          user = config.services.greetd.settings.default_session.user;
          group = config.users.users.${config.services.greetd.settings.default_session.user}.group;
          mode = "0750";
        }
      ];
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
      onBattery = "${lib.getExe' osConfig.systemd.package "systemd-ac-power"} ||";
      umbriel = lib.getExe osConfig.programs.umbriel.package;
      building = "${lib.getExe' pkgs.procps "pgrep"} -f 'nix-daemon --[s]tdio' >/dev/null ||";
      papirus = {
        dark = "Papirus-Dark";
        light = "Papirus";
      };
      icons = lib.mapAttrs (_: theme: "${theme}-{{closest_color}}") papirus;
      compare_to = "{{colors.primary.default.hex}}";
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
            ${lib.getExe pkgs.python3} ${../assets/papirus-folders.py} ${pkgs.papirus-icon-theme}/share/icons
          '';
      iconFile = "${config.xdg.cacheHome}/noctalia/icon-theme";
      mono = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
      wallpapersDir = "${config.xdg.userDirs.pictures}/wallpapers";
      accentFile = "${config.xdg.cacheHome}/noctalia/wallpaper-accent";
      wallpapers = {
        "mountains.jpg" = ../assets/wallpaper.jpg;
        "cosmic.webp" = "${inputs.omarchy-backgrounds}/ethereal/1-cosmic.webp";
        "meadow.webp" = "${inputs.omarchy-backgrounds}/ethereal/2-meadow.webp";
        "mist.webp" = "${inputs.omarchy-backgrounds}/jade-horse/01-mountain-horses.webp";
        "ink.webp" = "${inputs.omarchy-backgrounds}/jade-horse/02-ink-horse.webp";
        "blossoms.webp" = "${inputs.omarchy-backgrounds}/lupine/01-cherry-blossom-bokeh.webp";
        "clouds.webp" = "${inputs.omarchy-backgrounds}/lupine/03-pastel-clouds.webp";
        "nighthawks.webp" = "${inputs.omarchy-backgrounds}/nord/2-night-hawks.webp";
        "pyramids.webp" = "${inputs.omarchy-backgrounds}/retro-82/6-abstract-pyramids.webp";
        "lines.webp" = "${inputs.omarchy-backgrounds}/retro-82/3-glassy-lines.webp";
        "journey.webp" = "${inputs.omarchy-backgrounds}/retro-82/7-the-journey.webp";
        "launch.webp" = "${inputs.omarchy-backgrounds}/ristretto/0-launch.webp";
        "road.webp" = "${inputs.omarchy-backgrounds}/tokyo-night/1-winding-road.webp";
        "swirl-buck.webp" = "${inputs.omarchy-backgrounds}/tokyo-night/3-swirl-buck.webp";
        "sunset-lake.webp" = "${inputs.omarchy-backgrounds}/tokyo-night/4-sunset-lake.webp";
        "stairs.webp" = "${inputs.omarchy-backgrounds}/vantablack/1-twisted-stairs.webp";
        "layers.webp" = "${inputs.omarchy-backgrounds}/vantablack/3-layers-stacked.webp";
        "paper.webp" = "${inputs.omarchy-backgrounds}/white/1-white.webp";
        "folds.webp" = "${inputs.omarchy-backgrounds}/white/3-white.webp";
      };
      paletteWallpaper = pkgs.writeShellApplication {
        name = "palette-wallpaper";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.util-linux
          config.programs.noctalia.package
        ];
        text = ''
          state="${config.xdg.cacheHome}/noctalia/palette"
          mkdir -p -- "''${state%/*}"
          exec 9>"$state.lock"
          flock 9
          scheme=$(noctalia msg color-scheme-get) || exit 0
          dir="${wallpapersDir}"
          cur=$(noctalia msg wallpaper-get) || exit 0
          action=''${1-change}
          if [[ $cur == "$dir/"* && ! -f $cur ]]; then
            action=restore
          fi
          case "$scheme" in
            "wallpaper "?*)
              if [[ $action == restore ]]; then noctalia msg wallpaper-set "$dir/mountains.jpg"; fi
              printf '%s\n' "$scheme" >"$state"
              exit 0
              ;;
            "builtin "?*|"community "?*|"custom "?*) ;;
            *) exit 0 ;;
          esac

          read -r mode hue saturation < "${accentFile}" || exit 0
          [[ $mode == dark || $mode == light ]] || exit 0
          [[ $hue =~ ^[0-9]{1,3}$ && $saturation =~ ^[0-9]{1,3}$ ]] || exit 0
          if (( saturation < 10 )); then family=neutral
          elif (( hue < 15 || hue >= 345 )); then family=red
          elif (( hue < 58 )); then family=gold
          elif (( hue < 158 )); then family=green
          elif (( hue < 198 )); then family=teal
          elif (( hue < 252 )); then family=blue
          elif (( hue < 295 )); then family=violet
          else family=pink
          fi
          case "$mode:$family" in
            dark:neutral) pair=(stairs.webp layers.webp) ;;
            dark:red)     pair=(pyramids.webp journey.webp) ;;
            dark:gold)    pair=(launch.webp lines.webp) ;;
            dark:green)   pair=(ink.webp mist.webp) ;;
            dark:teal)    pair=(nighthawks.webp mountains.jpg) ;;
            dark:blue)    pair=(cosmic.webp nighthawks.webp) ;;
            dark:violet)  pair=(cosmic.webp sunset-lake.webp) ;;
            dark:pink)    pair=(road.webp swirl-buck.webp) ;;
            light:neutral) pair=(paper.webp folds.webp) ;;
            light:red)     pair=(clouds.webp journey.webp) ;;
            light:gold)    pair=(meadow.webp mountains.jpg) ;;
            light:green)   pair=(mist.webp mountains.jpg) ;;
            light:teal)    pair=(mist.webp blossoms.webp) ;;
            light:blue)    pair=(blossoms.webp meadow.webp) ;;
            light:violet)  pair=(clouds.webp meadow.webp) ;;
            light:pink)    pair=(clouds.webp blossoms.webp) ;;
          esac

          selection="$family $mode $scheme"
          last=$(cat -- "$state" 2>/dev/null) || last=
          if [[ $action == rotate ]]; then
            [[ $last == "$selection" ]] || exit 0
            [[ $cur == "$dir/''${pair[0]}" || $cur == "$dir/''${pair[1]}" ]] || exit 0
          elif [[ $action == change ]]; then
            [[ $last != "$selection" ]] || exit 0
            if [[ $last == *" $scheme" && $cur != "$dir/"* ]]; then
              printf '%s\n' "$selection" >"$state"
              exit 0
            fi
          fi
          next="$dir/''${pair[0]}"
          if [[ $cur -ef $next ]]; then next="$dir/''${pair[1]}"; fi
          noctalia msg wallpaper-set "$next"
          printf '%s\n' "$selection" >"$state"
        '';
      };
    in
    {
      programs.noctalia = {
        enable = true;
        systemd.enable = true;
        settings = {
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
            polkit_agent = true;
            launch_apps_as_systemd_services = true;
            clipboard_enabled = false;
            umbriel_overview_type_to_launch_enabled = true;
            umbriel_overview_close_on_launch_enabled = true;
            corner_radius_scale = 0;
            font_family = config.gtk.font.name;
            launcher = {
              layout = "simple";
              compact = true;
              categories = false;
              colorize_icons = true;
              show_app_origin_indicator = false;
            };
            panel = {
              open_near_click_control_center = true;
              open_near_click_session = true;
              transparency_mode = "soft";
            };
          };
          bar.default = {
            margin_ends = 0;
            margin_edge = 0;
            thickness = lib.mkDefault 32;
            font_family = mono;
            font_weight = 600;
            background_opacity = 1.0;
            radius = 0;
            capsule_radius = 0;
            shadow = false;
            widget_spacing = 8;
            dead_zone.actions = {
              left = "panel-toggle launcher";
              scroll_up = "workspace-switch prev";
              scroll_down = "workspace-switch next";
            };
            start = [
              "launcher"
              "workspaces"
              "agenda"
              "media"
            ];
            center = [ "clock" ];
            end = [
              "weather"
              "tray"
              "privacy"
              "tailnet"
              "bluetooth"
              "volume"
              "network"
              "sysmon"
              "battery"
              "notifications"
            ];
          };
          widget = {
            clock.format = "{:%A %H:%M}";
            workspaces = {
              style = "minimal";
              focused_output_only = true;
            };
            media = {
              hide_when_no_media = true;
              hide_when_idle = true;
              hide_album_art = true;
              hide_artist = true;
              max_length = 180;
            };
            privacy.hide_inactive = true;
            bluetooth.hide_when_no_connected_device = true;
            notifications.hide_when_no_unread = true;
            sysmon.visualization = "none";
            weather.show_condition = false;
            network.show_label = false;
            tailnet = {
              type = "rylos/tailnet:bar";
              show_count = false;
            };
            agenda.type = "marcos/agenda:bar";
          };
          weather = {
            enabled = true;
            unit = "metric";
          };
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
            enabled = [
              "rylos/tailnet"
              "marcos/agenda"
              "cleboost/zed-provider"
              "knyrps/nix-search"
            ];
            source = [
              {
                name = "local";
                kind = "path";
                location = "${../assets/noctalia-plugins}";
                enabled = true;
              }
              {
                name = "pinned";
                kind = "path";
                location = "${pkgs.callPackage ../pkgs/noctalia-plugins.nix { src = inputs.noctalia-plugins; }}";
                enabled = true;
              }
            ];
          };
          lockscreen = {
            transition = [ ];
            blur_intensity = 0.35;
            tint_intensity = 0.45;
          };
          lockscreen_widgets = {
            enabled = true;
            widget = lib.concatMapAttrs (
              output: _:
              let
                clock = format: cy: height: {
                  type = "clock";
                  inherit output cy;
                  cx = 260.0;
                  box_width = 400.0;
                  box_height = height;
                  settings = {
                    inherit format;
                    background = false;
                    center_text = true;
                  };
                };
              in
              {
                "time-${output}" = clock "{:%H:%M}" 150.0 140.0;
                "date-${output}" = clock "{:%a %d %b}" 250.0 44.0;
              }
            ) config.programs.umbriel.settings.output;
          };
          nightlight = {
            enabled = true;
            temperature_night = 3400;
          };
          idle.behavior = {
            lock = {
              timeout = 300;
              action = "lock";
            };
            screen-off = {
              timeout = 600;
              locked_timeout = 60;
              action = "screen_off";
            };
            suspend = {
              timeout = 900;
              action = "command";
              command = "${building} ${lib.getExe config.programs.noctalia.package} msg session lock-and-suspend";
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
              command = "${onBattery} ${lib.getExe config.programs.noctalia.package} msg session lock-and-suspend";
            };
          };
        };
      };
      systemd.user.services.noctalia.Unit.X-RestartIfChanged = false;
      programs.noctalia.settings = {
        hooks.colors_changed = [ (lib.getExe paletteWallpaper) ];
        notification = {
          background_opacity = 0.92;
          border_color = "primary";
          border_width = 2;
          colorize_icons = true;
          offset_x = 10;
          offset_y = 10;
        };
        osd.background_opacity = 0.92;
        wallpaper = {
          default.path = "${../assets/wallpaper.jpg}";
          transition = [ "fade" ];
          transition_duration = 500;
        };
      };
      systemd.user = {
        services.palette-wallpaper = {
          Unit.Description = "Next wallpaper in the active pair";
          Service = {
            Type = "oneshot";
            ExecStart = "${lib.getExe paletteWallpaper} rotate";
          };
        };
        timers.palette-wallpaper = {
          Unit = {
            Description = "Alternate the active wallpaper pair";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
          };
          Timer = {
            OnActiveSec = "30min";
            OnUnitActiveSec = "30min";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      };
      home.packages = [
        pkgs.papirus-icon-theme
        folders
        pkgs.sqlite
        pkgs.nix-search-tv
      ];
      home.file = lib.mapAttrs' (
        name: source:
        lib.nameValuePair "${lib.removePrefix "${config.home.homeDirectory}/" wallpapersDir}/${name}" {
          inherit source;
        }
      ) wallpapers;
      programs.noctalia.settings.theme.templates = {
        builtin_ids = [
          "gtk3"
          "gtk4"
          "qt"
        ];
        enable_community_templates = false;
        user = lib.mkMerge [
          {
            wallpaper-accent = {
              input_path = pkgs.writeText "wallpaper-accent" ''
                {{mode}} {{colors.primary.default.hue}} {{colors.primary.default.saturation}}
              '';
              output_path = accentFile;
              post_hook = lib.getExe paletteWallpaper;
            };
            icon-theme = {
              inherit compare_to colors_to_compare;
              input_path_modes = lib.mapAttrs (mode: pkgs.writeText "icon-theme-${mode}") icons;
              output_path = iconFile;
              post_hook = ''${lib.getExe pkgs.dconf} write /org/gnome/desktop/interface/icon-theme "'$(cat ${iconFile})'"'';
            };
          }
          (lib.genAttrs [ "qt5ct" "qt6ct" ] (ct: {
            inherit compare_to colors_to_compare;
            input_path_modes = lib.mapAttrs (
              mode: icon:
              pkgs.writeText "${ct}-${mode}.conf" (
                lib.generators.toINI { } {
                  Appearance = {
                    style = "Fusion";
                    custom_palette = true;
                    color_scheme_path = "${config.xdg.configHome}/${ct}/colors/noctalia.conf";
                    icon_theme = icon;
                    standard_dialogs = "default";
                  };
                }
              )
            ) icons;
            output_path = "${config.xdg.configHome}/${ct}/${ct}.conf";
          }))
        ];
      };
      gtk.enable = true;
      gtk.theme = {
        package = pkgs.adw-gtk3;
        name = "adw-gtk3";
      };
      xdg.configFile = {
        "gtk-3.0/gtk.css".text = ''@import url("noctalia.css");'';
        "gtk-4.0/gtk.css".text = ''
          @import url("file://${config.gtk.theme.package}/share/themes/${config.gtk.theme.name}/gtk-4.0/gtk.css");
          @import url("noctalia.css");
        '';
      };
    };
}
