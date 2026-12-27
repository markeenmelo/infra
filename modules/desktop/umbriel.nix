{
  config,
  inputs,
  lib,
  ...
}:
{
  flake.checks =
    import ../nix/_host-checks.nix { inherit config lib; } "desktop-config"
      (nixos: nixos.config.programs.umbriel.enable)
      (
        host: nixos:
        nixos.pkgs.runCommand "desktop-config-${host}" { } ''
          touch log
          ${lib.concatMapStrings
            (home: ''
              ${lib.getExe nixos.config.programs.umbriel.package} config validate -c ${
                home.xdg.configFile."umbriel/config.toml".source
              } 2>&1 | tee -a log
              ${lib.getExe home.programs.noctalia.package} config validate ${
                home.xdg.configFile."noctalia/config.toml".source
              } 2>&1 | tee -a log
              ${lib.optionalString (home.programs ? luciole) ''
                ${lib.getExe home.programs.luciole.package} config validate ${
                  home.xdg.configFile."luciole/config.toml".source
                } 2>&1 | tee -a log
              ''}
            '')
            (
              lib.filter (home: home.programs.umbriel.enable or false) (
                lib.attrValues nixos.config.home-manager.users
              )
            )
          }
          [ -z "$(grep WARN log)" ]
          touch $out
        ''
      );

  flake.modules.nixos.umbriel = {
    programs.umbriel.enable = true;
    environment.sessionVariables.NIXOS_OZONE_WL = "1";
  };

  flake.modules.nixos.desktop.imports = [ config.flake.modules.nixos.umbriel ];

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      spawn = package: "spawn ${lib.getExe package}";
      noctalia = args: "${spawn config.programs.noctalia.package} msg ${args}";
      panel = action: "${lib.getExe osConfig.programs.umbriel.package} msg output-${action} eDP-1";
      translucent = "^dev\\.hackr\\.rexia$";
      translucentBackground = [
        "^com\\.mitchellh\\.ghostty$"
        "^dev\\.noctalia\\.luciole$"
      ];
      stock = lib.importTOML "${inputs.umbriel}/examples/config.toml";
    in
    {
      imports = [
        inputs.umbriel.homeModules.default
        {
          options.fleet.outputWidths = lib.mkOption {
            type = lib.types.attrsOf lib.types.int;
            description = "Each Umbriel output's logical width in pixels, for what is placed from its right edge; an output with a `mode` fills it from that, any other sets it beside the output.";
          };
          config.fleet.outputWidths = lib.mapAttrs (
            _: output: lib.toInt (lib.head (lib.splitString "x" output.mode))
          ) (lib.filterAttrs (_: output: output ? mode) config.programs.umbriel.settings.output);
        }
      ];
      assertions = [
        {
          assertion =
            lib.versions.majorMinor osConfig.programs.umbriel.package.version
            == lib.versions.majorMinor (lib.importJSON ../../.tack/pins.lock.json).umbriel.version;
          message = "Umbriel's Home Manager module comes from the umbriel pin and its package from nixpkgs (${osConfig.programs.umbriel.package.version}): move the frozen pin only to nixpkgs' minor release";
        }
      ];
      programs.umbriel = {
        enable = true;
        package = null;
        settings = lib.mkMerge [
          {
            animation = {
              beziers = {
                easeOutQuint = [
                  0.23
                  1
                  0.32
                  1
                ];
                quick = [
                  0.15
                  0
                  0.1
                  1
                ];
              };
              curve = "easeOutQuint";
              duration_ms = 200;
              overview.workspace_curve = "easeOutQuint";
              border.duration_ms = 150;
              windows_in = {
                effect = "reveal";
                duration_ms = 220;
              };
              windows_out = {
                effect = "reveal";
                curve = "linear";
                duration_ms = 120;
              };
              windows_opacity = {
                curve = "quick";
                duration_ms = 180;
              };
              workspaces = {
                curve = "easeOutQuint";
                duration_ms = 200;
              };
              dim_unfocused.dim = 0.1;
            };
            general.show_cheatsheet = false;
            appearance = {
              blur.passes = 3;
              corner_radius = 10;
            };
            input = {
              keyboard = {
                repeat_rate = 40;
                repeat_delay = 300;
              };
              touchpad.click_method = "clickfinger";
            };
            layout = {
              extent_presets = [
                0.25
                0.333
                0.5
                0.667
              ];
              gap = 10;
            };
            layer_rule = [
              {
                match.namespace = "^noctalia-panel$";
                dim_behind = 0.3;
              }
              {
                match.namespace = "^noctalia-desktop-widget-marcos/today:today-";
                block_capture = true;
              }
            ];
            workspaces.back_and_forth = true;
            window_rule = [
              {
                match.is_only_window = true;
                border_width = 0;
              }
              {
                match.app_id = [ translucent ] ++ translucentBackground;
                blur_client_requests = false;
              }
              {
                match.app_id = translucent;
                opacity = 0.78;
              }
              {
                match = {
                  app_id = translucent;
                  is_focused = true;
                };
                opacity = 0.85;
              }
              {
                match = {
                  app_id = translucentBackground;
                  is_focused = false;
                };
                opacity = 0.92;
              }
              {
                match.app_id = "^[Bb]itwarden$";
                block_capture = true;
                default_floating = true;
                default_floating_size_px = {
                  width = 1100;
                  height = 750;
                };
              }
              {
                match = {
                  app_id = "^zen";
                  title = "^Extension: \\(Bitwarden";
                };
                block_capture = true;
                default_floating = true;
                default_floating_size_px = {
                  width = 420;
                  height = 640;
                };
              }
              {
                match = {
                  app_id = "^zen";
                  title = "^Picture-in-Picture$";
                };
                default_pinned = true;
                default_focused = false;
                default_floating_size_px = {
                  width = 640;
                  height = 360;
                };
                default_position = {
                  x = 24;
                  y = 24;
                  anchor = "bottom_right";
                };
              }
            ];
          }
          {
            keybinds = removeAttrs stock.keybinds [
              "Mod"
              "Mod+Return"
              "Mod+Ctrl+Space"
              "Mod+Shift+T"
              "Mod+Alt+F"
              "Mod+Ctrl+Minus"
              "Mod+Ctrl+Equal"
              "Mod+Alt+Left"
              "Mod+Alt+Right"
              "Mod+Ctrl+WheelUp"
              "Mod+Ctrl+WheelDown"
              "Mod+Escape"
              "Mod+Space"
              "Mod+Shift+Space"
              "Mod+Tab"
              "Mod+H"
              "Mod+J"
              "Mod+K"
              "Mod+L"
              "Mod+M"
              "Mod+Ctrl+F"
              "Mod+Comma"
              "Mod+Period"
              "Mod+Ctrl+Comma"
              "Mod+Ctrl+Period"
              "Mod+Shift+Escape"
              "Mod+W"
              "Mod+Up"
              "Mod+Down"
              "Mod+Shift+Up"
              "Mod+Shift+Down"
            ];
          }
          {
            effects.screen_cast = "vignette";
            include.files = [
              "${osConfig.programs.umbriel.package}/share/umbriel/effects/animation/reveal/effect.toml"
              "${osConfig.programs.umbriel.package}/share/umbriel/effects/screen/vignette/effect.toml"
              "${(pkgs.formats.toml { }).generate "umbriel-stock.toml" (removeAttrs stock [ "keybinds" ])}"
            ];
            include.optional.files = [ "noctalia.toml" ];
            events = {
              lid_close = panel "disable";
              lid_open = panel "enable";
            };
            keybinds = {
              "Mod+M" = {
                action = "window-toggle-maximize";
                repeat = false;
              };
              "Mod+Up" = "window-focus-or-output-up";
              "Mod+Down" = "window-focus-or-output-down";
              "Mod+Shift+Up" = "window-move-or-output-up";
              "Mod+Shift+Down" = "window-move-or-output-down";
              "Mod+A" = spawn inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo-desktop;
              "Mod+B" = spawn config.programs.zen-browser.package;
              "Mod+E" = spawn pkgs.luciole;
              "Mod+Z" = spawn config.programs.zed-editor.package;
              "Mod+Space" = noctalia "panel-toggle launcher";
              "Mod+Shift+Space" = noctalia "panel-toggle wallpaper";
              "Mod+N" = noctalia "panel-toggle control-center";
              "Mod+Escape" = noctalia "panel-toggle session";
              "Mod+L" = {
                action = noctalia "session lock";
                repeat = false;
              };
              "Mod+D" = {
                action = noctalia "notification-dnd-toggle";
                repeat = false;
              };
              "Mod+C" = {
                action = noctalia "caffeine-toggle";
                repeat = false;
              };
              "Mod+Slash" = "cheatsheet-toggle";
              "Mod+Tab" = {
                action = "overview-toggle";
                repeat = false;
              };
              "Alt+Tab" = noctalia "window-switcher hold";
              "Print" = noctalia "screenshot-region";
              "Mod+Shift+S" = noctalia "panel-toggle alexander/screen-toolkit:panel";
            };
          }
        ];
      };
      programs.noctalia.settings.theme.templates.builtin_ids = [ "umbriel" ];
    };
}
