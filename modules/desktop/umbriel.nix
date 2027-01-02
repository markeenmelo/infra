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
        let
          packages = inputs.pollen.packages.${nixos.pkgs.stdenv.hostPlatform.system};
        in
        nixos.pkgs.runCommand "desktop-config-${host}" { } ''
          touch log
          ${lib.concatMapStrings
            (home: ''
              ${lib.getExe nixos.config.programs.umbriel.package} config validate -c ${
                home.xdg.configFile."umbriel/config.toml".source
              } 2>&1 | tee -a log
              ${lib.getExe packages.pollen-desktop} config validate ${
                home.xdg.configFile."pollen/config.toml".source
              } 2>&1 | tee -a log
              ${lib.optionalString (home.xdg.configFile ? "luciole/config.toml") ''
                ${lib.getExe packages.luciole} config validate ${
                  home.xdg.configFile."luciole/config.toml".source
                } 2>&1 | tee -a log
              ''}
            '')
            (
              lib.filter (home: home.xdg.configFile ? "pollen/config.toml") (
                lib.attrValues nixos.config.home-manager.users
              )
            )
          }
          [ -z "$(grep -E "WARN|warning:" log)" ]
          touch $out
        ''
      );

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
      pollen = args: "spawn pollen-msg ${args}";
      panel = action: "${lib.getExe osConfig.programs.umbriel.package} msg output-${action} eDP-1";
      translucent = "^dev\\.hackr\\.rexia$";
      translucentBackground = "^dev\\.noctalia\\.luciole$";
      stock = lib.importTOML "${inputs.pollen}/umbriel/examples/config.toml";
      session = lib.importTOML "${inputs.pollen}/session/umbriel.toml";
    in
    {
      programs.umbriel = {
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
                match.namespace = "^pollen-panel$";
                dim_behind = 0.3;
              }
              {
                match.namespace = "^pollen-desktop-widget-marcos/today:today-";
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
                match.app_id = [
                  translucent
                  translucentBackground
                ];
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
              "Mod+Ctrl+L"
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
            keybinds = lib.mapAttrs (_: bind: { action = lib.mkForce bind.action; }) (
              lib.filterAttrs (key: _: lib.hasPrefix "XF86" key) session.keybinds
            );
          }
          {
            effects.screen_cast = "vignette";
            include.files = [
              "${osConfig.programs.umbriel.package}/share/umbriel/effects/animation/reveal/effect.toml"
              "${osConfig.programs.umbriel.package}/share/umbriel/effects/screen/vignette/effect.toml"
              "${(pkgs.formats.toml { }).generate "umbriel-stock.toml" (removeAttrs stock [ "keybinds" ])}"
            ];
            include.optional.files = [ "pollen-theme.toml" ];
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
              "Mod+B" = spawn config.programs.zen-browser.package;
              "Mod+E" = "spawn luciole";
              "Mod+Z" = spawn config.programs.zed-editor.package;
              "Mod+Space" = pollen "panel-toggle launcher";
              "Mod+Shift+Space" = pollen "panel-toggle wallpaper";
              "Mod+N" = pollen "panel-toggle control-center";
              "Mod+Escape" = pollen "panel-toggle session";
              "Mod+L" = {
                action = "session-lock";
                repeat = false;
              };
              "Mod+D" = {
                action = pollen "notification-dnd-toggle";
                repeat = false;
              };
              "Mod+C" = {
                action = pollen "caffeine-toggle";
                repeat = false;
              };
              "Mod+Slash" = "cheatsheet-toggle";
              "Mod+Tab" = {
                action = "overview-toggle";
                repeat = false;
              };
              "Mod+Shift+S" = pollen "screenshot-annotate";
            };
          }
        ];
      };
    };
}
