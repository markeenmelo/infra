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
        nixos.pkgs.runCommand "desktop-config-${host}" { } ''
          touch log
          ${lib.concatMapStrings
            (home: ''
              ${lib.getExe nixos.config.programs.umbriel.package} config validate -c ${
                home.xdg.configFile."umbriel/config.toml".source
              }
              ${lib.getExe home.programs.noctalia.package} config validate ${
                home.xdg.configFile."noctalia/config.toml".source
              } 2>&1 | tee -a log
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
      shaders = pkgs.runCommand "umbriel-shaders" { } ''
        mkdir "$out"
        cp -r ${inputs.noctalia-shaders}/LICENSES "$out/"
        substitute ${inputs.noctalia-shaders}/cursor/shake-locator/shader.glsl "$out/locator.glsl" \
          --replace-fail 'mix(kInnerColour, kOuterColour,' 'mix(umbriel_palette_at(0.0).rgb, umbriel_palette_at(0.25).rgb,'
        substitute ${inputs.noctalia-shaders}/border/accent-runner/shader.glsl "$out/runner.glsl" \
          --replace-fail 'vec4(color, native.a)' 'vec4(mix(native.rgb, color, 0.28), native.a)'
      '';
      translucent = [
        "^dev\\.noctalia\\.luciole$"
        "^dev\\.hackr\\.rexia$"
        "^com\\.mitchellh\\.ghostty$"
      ];
    in
    {
      imports = [ inputs.umbriel.homeModules.default ];
      assertions = [
        {
          assertion =
            lib.versions.majorMinor osConfig.programs.umbriel.package.version
            == lib.versions.majorMinor (lib.importJSON ../.tack/pins.lock.json).umbriel.version;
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
              layers = {
                enabled = true;
                effect = "panel-glide";
                duration_ms = 200;
                curve = "easeoutcubic";
              };
              windows_in = {
                style = "popin";
                scale = 0.94;
                duration_ms = 220;
              };
              windows_out = {
                style = "popin";
                scale = 0.94;
                curve = "linear";
                duration_ms = 120;
              };
              windows_opacity = {
                curve = "quick";
                duration_ms = 180;
              };
              workspaces.enabled = false;
              scratchpad = {
                effect = "scratchpad-fade";
                duration_ms = 200;
                curve = "easeoutcubic";
              };
            };
            effects = {
              cursor = "shake-locator";
              max_fps = 30;
              preset = {
                shake-locator = {
                  kind = "cursor";
                  shader = "${shaders}/locator.glsl";
                  palette = true;
                  radius = 132;
                };
                accent-runner = {
                  kind = "border";
                  shader = "${shaders}/runner.glsl";
                  palette = true;
                };
              };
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
            include.files = [
              "${osConfig.programs.umbriel.package}/share/umbriel/config.toml"
              "${inputs.noctalia-shaders}/animation/panel-glide/effect.toml"
              "${inputs.noctalia-shaders}/animation/scratchpad-fade/effect.toml"
            ];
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
                action = spawn config.programs.ghostty.package;
                repeat = false;
              };
              "Mod+Alt+2" = "window-set-primary-extent 0.5";
              "Mod+Alt+3" = "window-set-primary-extent 0.333";
              "Mod+Alt+4" = "window-set-primary-extent 0.25";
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
