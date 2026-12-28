{ inputs, ... }:
let
  lightFont = "NotoSans NFP Light";
in
{
  perSystem =
    { pkgs, ... }:
    {
      checks.noctalia-today = pkgs.runCommand "noctalia-today" { nativeBuildInputs = [ pkgs.luau ]; } ''
        sed -e '/^-- WIDGET$/{r ${../../assets/noctalia-plugins/today/widget.luau}' -e 'd}' ${../../assets/noctalia-today-test.luau} > test.luau
        luau test.luau
        touch "$out"
      '';
      checks.noctalia-drop-saved =
        pkgs.runCommand "noctalia-drop-saved" { nativeBuildInputs = [ pkgs.python3 ]; }
          ''
            clear() { python3 -I ${../../assets/noctalia-drop-saved.py} "$1"; }
            cat > mixed.toml <<'EOF'
            [theme]
            mode = "dark"

            [wallpaper]
            last_path = "/w/nord/a.png"

            [[wallpaper.favorite]]
            path = "/w/nord/a.png"
            palette_source = "builtin"
            builtin_palette = "Nord"

            [wallpaper.default]
            path = "/d.jpg"

            [[wallpaper.favorite]]
            path = "/w/ayu/b.png"
            palette_source = "builtin"
            builtin_palette = "Ayu"
            EOF
            printf '[theme]\nmode = "dark"\n\n[wallpaper]\nlast_path = "/w/nord/a.png"\n\n[wallpaper.default]\npath = "/d.jpg"\n\n' > mixed.want
            clear mixed.toml
            diff mixed.want mixed.toml
            clear mixed.toml
            diff mixed.want mixed.toml

            printf '[theme]\nmode = "dark"\n\n[[wallpaper.favorite]]\npath = "/a"\n' > only.toml
            clear only.toml
            printf '[theme]\nmode = "dark"\n\n' | diff - only.toml

            printf '[wallpaper]\n\n[[wallpaper.favorite]]\npath = "/a"\n' > header.toml
            clear header.toml
            printf '[wallpaper]\n\n' | diff - header.toml

            printf '[theme]\nmode = "dark"\n' > none.toml
            cp none.toml none.want
            clear none.toml
            cmp none.want none.toml

            for refused in '[wallpaper]\nfavorite = [ { path = "/a" } ]\n' '[[wallpaper.favorite]] # starred\npath = "/a"\n' 'desktop_widgets.enabled = true\n[theme]\nmode = "dark"\n' '[desktop_widgets] # saved\nenabled = true\n'; do
              printf "$refused" > refused.toml
              cp refused.toml refused.want
              if clear refused.toml; then exit 1; fi
              cmp refused.want refused.toml
            done

            printf '[desktop_widgets]\nschema_version = 2\nwidget_order = [ "calendar-DP-1" ]\n\n[desktop_widgets.widget.calendar-DP-1]\ntype = "calendar"\n\n[desktop_widgets.widget.calendar-DP-1.settings]\nbackground_opacity = 0.78\n\n[theme]\nmode = "dark"\n' > widgets.toml
            clear widgets.toml
            printf '[theme]\nmode = "dark"\n' | diff - widgets.toml

            printf '[[wallpaper.favorite]]\npath = "/a"\n\n[desktop_widgets]\nwidget_order = [ "a" ]\n\n[desktop_widgets.widget.a]\ntype = "calendar"\n\n[theme]\nmode = "dark"\n' > both.toml
            clear both.toml
            printf '[theme]\nmode = "dark"\n' | diff - both.toml

            printf '[lockscreen_widgets]\nwidget_order = [ "a" ]\n\n[lockscreen_widgets.widget.a]\ntype = "clock"\n\n[theme]\nmode = "dark"\n' > lockscreen.toml
            clear lockscreen.toml
            printf '[theme]\nmode = "dark"\n' | diff - lockscreen.toml
            touch $out
          '';
    };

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
              font_family = lightFont;
              hide_logo = true;
              scheme_selector_position = "hidden";
            };
            clock = {
              time_format = "{:%H:%M}";
              date_format = "%d %B";
              time_font_size = 128;
              date_font_size = 24;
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
            ${lib.getExe pkgs.python3} ${../../assets/papirus-folders.py} ${pkgs.papirus-icon-theme}/share/icons
          '';
      iconFile = "${config.xdg.cacheHome}/noctalia/icon-theme";
      r4chl = inputs.r4chl-wallpapers;
      vyrx = inputs.vyrx-wallpapers;
      palettes = {
        ayu = {
          preset.builtin_palette = "Ayu";
          images = map (file: "${vyrx}/others/${file}") [
            "astronaut.png"
            "car_on_mars.jpg"
            "a_landscape_of_mountains_and_a_sunset.png"
            "akane.jpg"
            "sunset-illustration.jpg"
          ];
        };
        catppuccin = {
          preset.builtin_palette = "Catppuccin";
          images = map (file: "${r4chl}/Catppuccin/${file}") [
            "Green_Energy.jpg"
            "JapaneseStreetView.jpg"
            "diliara-garifullina-AUVRWz03b2Q-unsplash.jpg"
            "freezydreamin-quS7YOKdiXA-unsplash.jpg"
            "jake-nebov-oTPtkma3bjw-unsplash.jpg"
            "piotr-chrobot-6oUsyeYXgTg-unsplash.jpg"
            "sunset_yosemite_valley_oleg_chursin.jpg"
            "tree_in_water_anaka_otago_ken_cheung.jpg"
          ];
        };
        dracula = {
          preset.builtin_palette = "Dracula";
          images = map (file: "${vyrx}/others/${file}") [
            "landscape2.jpg"
            "lakeside_sunset.png"
            "mountain_dragon_pink.jpg"
            "rebellious_tower.png"
          ];
        };
        eldritch = {
          preset.builtin_palette = "Eldritch";
          images = map (file: "${vyrx}/others/${file}") [
            "Space-Nebula.png"
            "colorful-planets.jpg"
            "nord-street.png"
          ];
        };
        everforest = {
          preset.custom_palette = "Everforest";
          images = map (file: "${r4chl}/Everforest/${file}") [
            "andre-benz-qi2hmCwlhcE-unsplash.jpg"
            "dan-otis-OYFHT4X5isg-unsplash.jpg"
            "florian-olivo-61R7g-mXxiM-unsplash.jpg"
            "florian-olivo-Xdtsflkdi0M-unsplash.jpg"
            "wallhaven-1j7d2w.jpg"
          ];
        };
        gruvbox = {
          preset.builtin_palette = "Gruvbox";
          images = map (file: "${vyrx}/gruvbox/${file}") [
            "a_bicycle_leaning_against_a_wall.jpg"
            "b-820.jpg"
            "dense-forest.jpg"
            "palms.png"
            "wallhaven_wypo96.jpg"
          ];
        };
        kanagawa = {
          preset.builtin_palette = "Kanagawa";
          images = map (file: "${r4chl}/Gruvbox (& Kanagawa)/${file}") [
            "darran-shen-XGWZTHwff08-unsplash.jpg"
            "george-dagerotip-uAbzbIphr4s-unsplash.jpg"
            "laro-agustina-6EejVqsD2VI-unsplash.jpg"
            "leif-niemczik-Gp8R_D5klig-unsplash.jpg"
            "pexels-evgeny-tchebotarev-2187605.jpg"
            "tianshu-liu-SBK40fdKbAg-unsplash.jpg"
            "yuya-yoshioka-0IvwihAQy5s-unsplash.jpg"
          ];
        };
        noctalia = {
          preset.builtin_palette = "Noctalia";
          images = map (file: "${vyrx}/others/${file}") [
            "aamis.jpg"
            "patterns.jpg"
            "spaceship-start.jpg"
          ];
        };
        nord = {
          preset.builtin_palette = "Nord";
          images = map (file: "${vyrx}/nord/${file}") [
            "a_blue_and_grey_background.png"
            "a_blue_and_white_dots.png"
            "a_blue_sky_over_a_mountain_range.png"
            "a_group_of_people_standing_at_a_bar.png"
            "a_group_of_pink_flowers.png"
            "a_red_sports_car_parked_in_a_garage.png"
          ];
        };
        rose-pine = {
          preset.builtin_palette = "Rosé Pine";
          images = map (file: "${vyrx}/others/${file}") [
            "afternoon.jpg"
            "pastel-car.png"
            "pastel-city.png"
          ];
        };
        tokyo-night = {
          preset.builtin_palette = "Tokyo-Night";
          images = map (file: "${r4chl}/Tokyo Night/${file}") [
            "alex-knight-5-GNa303REg-unsplash.jpg"
            "freeman-zhou-plX7xeNb3Yo-unsplash.jpg"
            "ian-valerio-pPlJrcLvPvw-unsplash.jpg"
            "kevin-laminto-7PqRZK6rbaE-unsplash.jpg"
            "sora-sagano-FAFPHHh8lnc-unsplash.jpg"
          ];
        };
      };
      wallpapers = lib.concatLists (
        lib.mapAttrsToList (
          slug: palette:
          map (image: {
            inherit image;
            inherit (palette) preset;
            name = "${slug}/${baseNameOf image}";
          }) palette.images
        ) palettes
      );
      mono = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
    in
    {
      programs.noctalia = {
        customPalettes.Everforest = lib.importJSON "${inputs.noctalia-palettes}/Everforest/Everforest.json";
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
            greeter_sync.auto_sync = true;
            launch_apps_as_systemd_services = true;
            clipboard_enabled = false;
            umbriel_overview_type_to_launch_enabled = true;
            umbriel_overview_close_on_launch_enabled = true;
            corner_radius_scale = 0.8;
            font_family = config.gtk.font.name;
            launcher = {
              layout = "simple";
              compact = true;
              categories = false;
              show_app_origin_indicator = false;
            };
            panel = {
              open_near_click_control_center = true;
              open_near_click_session = true;
              session_placement = "floating";
              transparency_mode = "soft";
              floating_offset = 10;
            };
          };
          bar.default = {
            margin_ends = 10;
            margin_edge = 10;
            thickness = lib.mkDefault 32;
            font_family = mono;
            font_weight = 600;
            background_opacity = 0.78;
            radius = 10;
            shadow = false;
            widget_spacing = 8;
            dead_zone.actions = {
              left = "panel-toggle launcher";
              scroll_up = "workspace-switch prev";
              scroll_down = "workspace-switch next";
            };
            start = [
              "taskbar"
              "active_window"
              "gap"
              "media"
            ];
            center = [
              "agenda"
              "clock"
            ];
            end = [
              "screen-toolkit"
              "privacy"
              "awake"
              "tray"
              "git"
              "gap"
              "tailscale"
              "network"
              "phone"
              "bluetooth"
              "volume"
              "battery"
              "notifications"
            ];
          };
          widget = {
            gap = {
              type = "spacer";
              length = 12;
            };
            clock = {
              format = "{:%d %b %H:%M}";
              tooltip_format = "{:%d %B %Y}";
              anchor = true;
            };
            tray.drawer = true;
            volume.peek = true;
            battery.hide_when_full = true;
            taskbar = {
              group_by_workspace = true;
              hide_empty_workspaces = true;
              group_single_icon_per_app = true;
              workspace_group_capsule = false;
              workspace_label_placement = "inside";
              label_source = "id";
              minimal = true;
              focused_output_only = true;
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
              show_progress = true;
              title_scroll = "on_hover";
              max_length = 180;
            };
            privacy.hide_inactive = true;
            bluetooth.hide_when_no_connected_device = true;
            notifications.hide_when_no_unread = true;
            network.show_label = false;
            tailscale = {
              type = "davemhammer/tailscale:status";
              show_counts = false;
            };
            agenda.type = "marcos/agenda:bar";
            awake.type = "marcos/awake:bar";
            phone.type = "icefish/phone-connect:bar";
            git.type = "tphilippot/git_companion:widget";
            screen-toolkit.type = "alexander/screen-toolkit:widget";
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
          plugin_settings = {
            "tphilippot/git_companion".platform = "gitea";
            "alexander/screen-toolkit".hide-when-unused = true;
            "icefish/phone-connect".battery_display = "hidden";
          };
          plugins = {
            enabled = [
              "davemhammer/tailscale"
              "marcos/agenda"
              "marcos/awake"
              "marcos/today"
              "cleboost/zed-provider"
              "knyrps/nix-search"
              "tphilippot/git_companion"
              "alexander/screen-toolkit"
              "icefish/phone-connect"
            ];
            source = [
              {
                name = "local";
                kind = "path";
                location = "${pkgs.runCommand "noctalia-local-plugins" { } ''
                  cp -r ${../../assets/noctalia-plugins} "$out"
                  chmod -R u+w "$out"
                  cp -r ${inputs.noctalia-plugins}/modernclock/fonts "$out/today/fonts"
                  test -f "$out/today/fonts/fn-octahedron-v11.otf"
                  test -f "$out/today/fonts/Poppins.ttf"
                ''}";
                enabled = true;
              }
              {
                name = "pinned";
                kind = "path";
                location = "${pkgs.callPackage ../../pkgs/noctalia-plugins.nix { src = inputs.noctalia-plugins; }}";
                enabled = true;
              }
            ];
          };
          control_center.shortcuts = map (type: { inherit type; }) [
            "wifi"
            "bluetooth"
            "notification"
            "caffeine"
            "nightlight"
            "dark_mode"
          ];
          lockscreen = {
            transition = [ ];
            blurred_desktop = true;
            blur_intensity = 1.0;
            tint_intensity = 0.45;
          };
          lockscreen_widgets = {
            enabled = true;
            widget = lib.concatMapAttrs (
              output: _:
              let
                clock = format: cy: width: height: {
                  type = "clock";
                  inherit output cy;
                  cx = 50.0;
                  placement_width = 100.0;
                  placement_height = 100.0;
                  box_width = width;
                  box_height = height;
                  settings = {
                    inherit format;
                    font_family = lightFont;
                    background = false;
                    center_text = true;
                  };
                };
              in
              {
                "time-${output}" = clock "{:%H:%M}" 33.0 1000.0 200.0;
                "date-${output}" = clock "{:%d %B}" 46.0 600.0 60.0;
              }
            ) config.programs.umbriel.settings.output;
          };
          desktop_widgets = {
            enabled = true;
            widget = lib.concatMapAttrs (output: _: {
              "today-${output}" = {
                type = "marcos/today:today";
                inherit output;
                cx = config.fleet.outputWidths.${output} - 390.0;
                cy = 187.0;
                box_width = 760.0;
                box_height = 270.0;
                settings.background = false;
              };
            }) config.programs.umbriel.settings.output;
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
              command = "${onBattery} ${building} ${lib.getExe config.programs.noctalia.package} msg session lock-and-suspend";
            };
          };
        };
      };
      systemd.user.services.noctalia.Unit.X-RestartIfChanged = false;
      programs.noctalia.settings = {
        notification = {
          background_opacity = 0.85;
          border_color = "primary";
          border_width = 2;
          offset_x = 10;
          offset_y = 10;
        };
        osd = {
          background_opacity = 0.85;
          follow_focused_output = true;
        };
        wallpaper = {
          default.path = "${../../assets/wallpaper.jpg}";
          favorite = map (
            wallpaper:
            lib.mkMerge [
              { path = "${config.xdg.dataHome}/wallpapers/${wallpaper.name}"; }
              wallpaper.preset
              { palette_source = if wallpaper.preset ? builtin_palette then "builtin" else "custom"; }
            ]
          ) wallpapers;
          transition = [ "disc" ];
          transition_duration = 1000;
        };
      };
      home.activation.noctaliaSaved = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        settings="${config.xdg.stateHome}/noctalia/settings.toml"
        if [[ -v DRY_RUN ]]; then
          echo "Would drop the favourites and the desktop and lock-screen widgets saved in $settings"
        elif [[ -f $settings ]]; then
          (umask 077; ${lib.getExe pkgs.python3} -I ${../../assets/noctalia-drop-saved.py} "$settings") || true
        fi
      '';
      xdg.dataFile.applications = {
        recursive = true;
        source = pkgs.runCommand "hidden-launcher-entries" { } ''
          mkdir "$out"
          for entry in \
            ${pkgs.libsForQt5.qt5ct}/share/applications/qt5ct.desktop \
            ${pkgs.qt6Packages.qt6ct}/share/applications/qt6ct.desktop \
            ${osConfig.services.printing.package}/share/applications/cups.desktop \
            ${config.programs.noctalia.package}/share/applications/dev.noctalia.Noctalia.desktop \
            ${config.programs.zellij.package}/share/applications/dev.zellij.Zellij.desktop \
            ${config.services.kdeconnect.package}/share/applications/org.kde.kdeconnect.nonplasma.desktop \
            ${config.programs.btop.package}/share/applications/btop.desktop \
            ${pkgs.neovim-unwrapped}/share/applications/org.neovim.nvim.desktop; do
            sed '/^\[Desktop Entry\]$/a NoDisplay=true' "$entry" > "$out/''${entry##*/}"
          done
        '';
      };
      xdg.dataFile.wallpapers.source = pkgs.runCommand "wallpapers" { } (
        lib.concatMapStrings (wallpaper: ''
          install -Dm444 ${lib.escapeShellArg "${wallpaper.image}"} "$out"/${lib.escapeShellArg wallpaper.name}
        '') wallpapers
      );
      home.packages = [
        pkgs.papirus-icon-theme
        folders
        pkgs.sqlite
        pkgs.nix-search-tv
        pkgs.jq
        pkgs.gitea-cli
        pkgs.slurp
        (pkgs.tesseract.override { enableLanguages = [ "eng" ]; })
        pkgs.imagemagick
        pkgs.zbar
        pkgs.qrencode
        pkgs.wl-screenrec
        pkgs.ffmpeg
        pkgs.pulseaudio
      ];
      programs.noctalia.settings.theme.templates = {
        builtin_ids = [
          "gtk3"
          "gtk4"
          "luciole"
          "qt"
        ];
        enable_community_templates = false;
        user = lib.mkMerge [
          {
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
