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
      scaled = lib.filterAttrs (_: output: output ? scale) outputs;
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
              scales = lib.mkIf (scaled != { }) (entries scaled (output: toString output.scale));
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
      icons = {
        dark = "Papirus-Dark";
        light = "Papirus";
      };
      iconFile = "${config.xdg.cacheHome}/noctalia/icon-theme";
      mono = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
      walls =
        prefix: dir:
        lib.mapAttrsToList (name: _: {
          name = "${prefix}-${name}";
          path = "${dir}/${name}";
        }) (builtins.readDir dir);
      dirs =
        dir: lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir));
      wallpapersDir = "${config.xdg.userDirs.pictures}/wallpapers";
      link =
        source: palettes:
        map (palette: {
          name = "${lib.removePrefix "${config.home.homeDirectory}/" wallpapersDir}/${palette}";
          value = { inherit source; };
        }) palettes;
      omarchyThemes = {
        catppuccin = [
          "catppuccin"
          "catppuccin-latte"
        ];
        everforest = [ "everforest" ];
        gruvbox = [ "gruvbox" ];
        kanagawa = [ "kanagawa" ];
        nordic = [ "nord" ];
        rosepine = [ "rose-pine" ];
        tokyonight = [ "tokyo-night" ];
      };
      family =
        folder:
        pkgs.linkFarm "wallpapers-${folder}" (
          walls "collection" "${inputs.wallpapers}/wallpapers/${folder}"
          ++ lib.concatMap (
            theme:
            lib.filter (wall: !lib.hasSuffix "omarchy.webp" wall.name) (
              walls "omarchy-${theme}" "${inputs.omarchy-backgrounds}/${theme}"
            )
          ) (omarchyThemes.${folder} or [ ])
        );
      ayuWalls = pkgs.linkFarm "ayu-wallpapers" (
        walls "themectl-dark" "${inputs.ayu-wallpapers}/wallpaper/dark"
        ++ walls "themectl-light" "${inputs.ayu-wallpapers}/wallpaper/light"
        ++ walls "omarchy-dark" "${inputs.omarchy-ayu-dark}/backgrounds"
        ++ walls "omarchy-light" "${inputs.omarchy-ayu-light}/backgrounds"
      );
      eldritchWalls = pkgs.linkFarm "eldritch-wallpapers" (
        lib.concatMap (
          set:
          lib.concatMap (
            name:
            let
              path = "${inputs.eldritch-wallpapers}/wallpaper/${set}/${name}/3840x2160.png";
            in
            lib.optional (builtins.pathExists path) {
              name = "${set}-${name}.png";
              inherit path;
            }
          ) (dirs "${inputs.eldritch-wallpapers}/wallpaper/${set}")
        ) (dirs "${inputs.eldritch-wallpapers}/wallpaper")
        ++ walls "omarchy" "${inputs.eldritch-omarchy}/backgrounds"
      );
      paletteWallpaper = pkgs.writeShellApplication {
        name = "palette-wallpaper";
        runtimeInputs = [
          pkgs.coreutils
          config.programs.noctalia.package
        ];
        text = ''
          read -r source name <<<"$(noctalia msg color-scheme-get)"
          [[ -n $name ]] || exit 0
          dir="${config.xdg.userDirs.pictures}/wallpapers/$name"
          cur=$(noctalia msg wallpaper-get) || cur=
          shopt -s nullglob nocaseglob
          files=("$dir"/*.{jpg,jpeg,png,webp})
          inside=
          same=
          if [[ -n $cur ]] && (( ''${#files[@]} )); then
            curreal=$(realpath -m -- "$cur")
            mapfile -t reals < <(realpath -m -- "''${files[@]}")
            for i in "''${!files[@]}"; do
              if [[ ''${reals[i]} == "$curreal" ]]; then
                inside=1
                same=''${files[i]}
                break
              fi
            done
          fi
          if [[ -z $inside && -n $cur && ! -e $cur && $(realpath -m -- "''${cur%/*}") == "$(realpath -m -- "$dir")" ]]; then
            inside=1
          fi
          if [[ ''${1-} == rotate ]]; then
            [[ $source != wallpaper && -n $inside ]] || exit 0
          else
            state="${config.xdg.cacheHome}/noctalia/palette"
            last=$(cat -- "$state" 2>/dev/null) || last=
            mkdir -p -- "''${state%/*}"
            printf '%s\n' "$source $name" >"$state"
            [[ -n $last && $last != "$source $name" && $source != wallpaper && -z $inside ]] || exit 0
          fi
          walls=()
          for wall in "''${files[@]}"; do
            [[ $wall == "$same" ]] || walls+=("$wall")
          done
          (( ''${#walls[@]} )) || exit 0
          noctalia msg wallpaper-set "''${walls[RANDOM % ''${#walls[@]}]}"
        '';
      };
    in
    {
      programs.noctalia = {
        enable = true;
        package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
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
            ];
            center = [
              "clock"
              "agenda"
              "weather"
            ];
            end = [
              "tray"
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
          lockscreen.transition = [ ];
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
        notification.background_opacity = 0.92;
        osd.background_opacity = 0.92;
        wallpaper = {
          default.path = "${../assets/wallpaper.jpg}";
          transition = [ "fade" ];
          transition_duration = 500;
        };
      };
      systemd.user = {
        services.palette-wallpaper = {
          Unit.Description = "Next wallpaper from the palette's folder";
          Service = {
            Type = "oneshot";
            ExecStart = "${lib.getExe paletteWallpaper} rotate";
          };
        };
        timers.palette-wallpaper = {
          Unit = {
            Description = "Rotate the wallpaper within the palette's folder";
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
      home.packages = [ pkgs.papirus-icon-theme ];
      home.file = lib.listToAttrs (
        link ayuWalls [
          "Ayu"
          "Ayu Blue"
          "Ayu Green"
          "Ayu Red"
        ]
        ++ link eldritchWalls [ "Eldritch" ]
        ++ lib.concatLists (
          lib.mapAttrsToList (folder: link (family folder)) {
            catppuccin = [
              "Catppuccin"
              "Cattppuccin Abyssal"
              "Catppuccin Frappe Blue"
              "Catppuccin Frappe Green"
              "Catppuccin Frappe Lavender"
              "Catppuccin Frappe Mauve"
              "Catppuccin Frappe Peach"
              "Catppuccin Frappe Pink"
              "Catppuccin Frappe Rosewater"
              "Catppuccin Frappe Sapphire"
              "Catppuccin Macchiato Blue"
              "Catppuccin Macchiato Green"
              "Catppuccin Macchiato Lavender"
              "Catppuccin Macchiato Mauve"
              "Catppuccin Macchiato Peach"
              "Catppuccin Macchiato Pink"
              "Catppuccin Macchiato Rosewater"
              "Catppuccin Macchiato Sapphire"
              "Catppuccin Mocha Blue"
              "Catppuccin Mocha Green"
              "Catppuccin Mocha Lavender"
              "Catppuccin Mocha Maroon"
              "Catppuccin Mocha Mauve-Lavender"
              "Catppuccin Mocha Peach"
              "Catppuccin Mocha Pink"
              "Catppuccin Mocha Rosewater"
              "Catppuccin Mocha Sapphire"
            ];
            dracula = [ "Dracula" ];
            everforest = [
              "Everforest"
              "Everforest Alt"
              "Everforest Material"
            ];
            gruvbox = [
              "Gruvbox"
              "GruvboxAlt"
              "Gruvbox Material"
              "Gruvbox Material Hard"
              "Gruvbox Material Medium"
            ];
            kanagawa = [
              "Kanagawa"
              "Kanagawa Dragon"
              "Kanagawa Kasumi"
              "Kanagawa Paper"
            ];
            nordic = [
              "Nord"
              "Nord Aurora"
            ];
            rosepine = [
              "Rosé Pine"
              "Rose Pine Alt"
              "Rose Pine Moon"
              "Rose Pine Moon Alt"
            ];
            solarized = [
              "Solarized"
              "Solarized Osaka"
            ];
            tokyonight = [
              "Tokyo-Night"
              "Tokyo Night Moon"
              "Tokyo Night Storm"
            ];
          }
        )
      );
      programs.noctalia.settings.theme.templates = {
        builtin_ids = [
          "gtk3"
          "gtk4"
          "qt"
        ];
        enable_community_templates = false;
        user = lib.mkMerge [
          {
            icon-theme = {
              input_path_modes = lib.mapAttrs (mode: pkgs.writeText "icon-theme-${mode}") icons;
              output_path = iconFile;
              post_hook = ''${lib.getExe pkgs.dconf} write /org/gnome/desktop/interface/icon-theme "'$(cat ${iconFile})'"'';
            };
          }
          (lib.genAttrs [ "qt5ct" "qt6ct" ] (ct: {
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
                  Fonts = lib.mapAttrs (_: name: ''"${name},${toString config.gtk.font.size}"'') {
                    fixed = mono;
                    general = config.gtk.font.name;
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
