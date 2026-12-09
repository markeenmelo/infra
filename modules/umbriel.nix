{
  config,
  inputs,
  lib,
  ...
}:
{
  flake.checks =
    import ./_host-checks.nix { inherit config lib; } "desktop-config"
      (nixos: nixos.config.programs.umbriel.enable)
      (
        host: nixos:
        let
          home = nixos.config.home-manager.users.marcos;
          driverMesa = nixos.config.hardware.graphics.package.version;
          sameMesa =
            pin:
            let
              mesa =
                inputs.${pin}.inputs.nixpkgs.legacyPackages.${nixos.pkgs.stdenv.hostPlatform.system}.mesa.version;
            in
            ''
              [ "${mesa}" = "${driverMesa}" ] || {
                echo "${pin}'s nixpkgs has mesa ${mesa}, the drivers loaded into it are mesa ${driverMesa}" >&2
                exit 1
              }
            '';
        in
        nixos.pkgs.runCommand "desktop-config-${host}" { } ''
          ${sameMesa "umbriel"}
          ${sameMesa "noctalia"}
          ${lib.getExe nixos.config.programs.umbriel.package} config validate -c ${
            home.xdg.configFile."umbriel/config.toml".source
          }
          ${lib.getExe home.programs.noctalia.package} config validate ${
            home.xdg.configFile."noctalia/config.toml".source
          } 2>&1 | tee log
          [ -z "$(grep WARN log)" ]
          touch $out
        ''
      );

  flake.modules.nixos.desktop =
    { pkgs, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
    in
    {
      programs.umbriel = {
        enable = true;
        package = inputs.umbriel.packages.${system}.default;
        portalPackage = inputs.umbriel.packages.${system}.xdg-desktop-portal-umbriel;
      };
      environment.sessionVariables.NIXOS_OZONE_WL = "1";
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
      spawn = package: "spawn ${lib.getExe package}";
      noctalia = args: "${spawn config.programs.noctalia.package} msg ${args}";
      panel = action: "${lib.getExe osConfig.programs.umbriel.package} msg output-${action} eDP-1";
      translucent = [
        "^dev\\.noctalia\\.luciole$"
        "^dev\\.shuv\\.rex-rune$"
        "^com\\.mitchellh\\.ghostty$"
      ];
    in
    {
      imports = [ inputs.umbriel.homeModules.default ];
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
              duration_ms = 300;
              overview.workspace_curve = "easeOutQuint";
              border.duration_ms = 431;
              layers.duration_ms = 320;
              windows_in = {
                style = "popin";
                scale = 0.87;
                duration_ms = 328;
              };
              windows_out = {
                style = "popin";
                scale = 0.87;
                curve = "linear";
                duration_ms = 119;
              };
              windows_opacity = {
                curve = "quick";
                duration_ms = 242;
              };
              workspaces.enabled = false;
            };
            general.show_cheatsheet = false;
            appearance.corner_radius = 0;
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
            window_rule = [
              {
                match.app_id = translucent;
                opacity = 0.96;
              }
              {
                match = {
                  app_id = translucent;
                  is_focused = true;
                };
                opacity = 0.985;
              }
              {
                match.app_id = "^[Bb]itwarden$";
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
            include.files = [ "${osConfig.programs.umbriel.package}/share/umbriel/config.toml" ];
            include.optional.files = [ "noctalia.toml" ];
            events = {
              lid_close = panel "disable";
              lid_open = panel "enable";
            };
            scratchpad = [
              {
                name = "terminal";
                spawn_when_empty = "${lib.getExe config.programs.ghostty.package} -e ${lib.getExe config.programs.zellij.package} attach --create scratchpad";
                hide_when_empty = true;
              }
            ];
            keybinds = {
              "Mod+Shift+Return" = {
                action = "scratchpad-toggle terminal";
                repeat = false;
              };
              "Mod+Return" = {
                action = spawn inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default;
                repeat = false;
              };
              "Mod+B" = spawn config.programs.zen-browser.package;
              "Mod+E" = spawn config.programs.luciole.package;
              "Mod+Escape" = noctalia "panel-toggle session";
              "Mod+Slash" = "cheatsheet-toggle";
              "Mod+Space" = noctalia "panel-toggle launcher";
              # shortcut: Umbriel cannot unbind a stock key, so the stock bare-Mod launcher and scratchpad binds do nothing through cheatsheet-close; drop when it can
              "Mod" = "cheatsheet-close";
              "Mod+Shift+Space" = "cheatsheet-close";
              "Mod+Tab" = "cheatsheet-close";
              "Mod+Z" = spawn config.programs.zed-editor.package;
              "Alt+Tab" = noctalia "window-switcher hold";
              "Alt+Shift+Tab" = noctalia "window-switcher hold reverse";
              "Mod+Shift+A" = noctalia "screenshot-annotate";
              "Mod+Ctrl+A" = noctalia "annotate";
              "Mod+N" = noctalia "panel-toggle control-center";
              "Mod+Ctrl+Space" = noctalia "panel-toggle wallpaper";
              "Mod+Shift+L" = noctalia "session lock";
              "Print" = noctalia "screenshot-region";
              "Shift+Print" = noctalia "screenshot-fullscreen";
            };
          }
        ];
      };
      programs.noctalia.settings.theme.templates.builtin_ids = [ "umbriel" ];
    };
}
