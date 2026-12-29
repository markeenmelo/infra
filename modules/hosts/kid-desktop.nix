{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.flake.modules.nixos)
    gamemode
    operator-login
    steam
    umbriel
    ;
in
{
  flake.modules.nixos.kid-desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        gamemode
        operator-login
        steam
        umbriel
      ];
      fonts = {
        enableDefaultPackages = false;
        packages = [
          pkgs.dejavu_fonts
          pkgs.noto-fonts-color-emoji
        ];
      };
      services.displayManager.noctalia-greeter = {
        enable = true;
        settings = {
          session.default = "Umbriel";
          user.default = "ian";
        };
      };
      services.greetd.settings.initial_session = {
        user = "ian";
        command = lib.getExe' config.programs.umbriel.package "start-umbriel";
      };
      home-manager.users.ian = hm: {
        imports = [
          inputs.umbriel.homeModules.default
          homeManager.minecraft
        ];
        home.stateVersion = config.system.stateVersion;
        home.packages = [ pkgs.luciole ];
        programs.umbriel = {
          enable = true;
          package = null;
          settings = {
            layout.mode = "stacking";
            appearance.title_bar.mode = "on";
            input.touchpad.gestures = lib.genAttrs [ "three_finger" "four_finger" ] (
              _:
              lib.genAttrs [
                "up"
                "down"
                "left"
                "right"
              ] (_: "none")
            );
            keybinds =
              let
                noctalia = args: "spawn ${lib.getExe hm.config.programs.noctalia.package} msg ${args}";
                key = args: {
                  action = noctalia args;
                  allow_when_locked = true;
                };
              in
              {
                "Mod" = noctalia "panel-toggle launcher";
                "Alt+Tab" = noctalia "window-switcher hold";
                "Alt+F4" = {
                  action = "window-close";
                  repeat = false;
                };
                "XF86AudioRaiseVolume" = key "volume-up";
                "XF86AudioLowerVolume" = key "volume-down";
                "XF86AudioMute" = {
                  action = noctalia "volume-mute";
                  allow_when_locked = true;
                  repeat = false;
                };
                "XF86MonBrightnessUp" = key "brightness-up";
                "XF86MonBrightnessDown" = key "brightness-down";
              };
          };
        };
        programs.noctalia = {
          enable = true;
          systemd.enable = true;
          settings = {
            idle.behavior = {
              screen-off = {
                timeout = 600;
                action = "screen_off";
              };
              suspend = {
                timeout = 1800;
                action = "command";
                command = "${lib.getExe' pkgs.procps "pgrep"} -f 'nix-daemon --[s]tdio' >/dev/null || ${lib.getExe' config.systemd.package "systemctl"} suspend";
              };
            };
            wallpaper.default.path = "${../../assets/wallpaper.jpg}";
            shell.session.actions = [
              {
                action = "shutdown";
                shortcut = "1";
              }
              {
                action = "reboot";
                shortcut = "2";
              }
            ];
            bar.default = {
              start = [ "launcher" ];
              center = [ "clock" ];
              end = [
                "tray"
                "bluetooth"
                "volume"
                "brightness"
                "battery"
                "session"
              ];
            };
            dock = {
              enabled = true;
              pinned = [
                "brave-origin"
                "steam"
                "minecraft-online"
                "godzilla-online"
                "dev.noctalia.luciole"
              ];
            };
          };
        };
      };
      users.users.ian = {
        isNormalUser = true;
        uid = 1001;
        description = "Ian";
        extraGroups = [ "gamemode" ];
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/home/ian";
          user = "ian";
          group = "users";
          mode = "0700";
        }
        "/var/lib/bluetooth"
        "/var/lib/NetworkManager"
        "/var/lib/systemd/backlight"
      ];
      programs.brave = {
        enable = true;
        package = pkgs.brave-origin;
        policies = {
          DnsOverHttpsMode = "off";
          TorDisabled = true;
          BraveVPNDisabled = true;
          ExtensionInstallBlocklist = [ "*" ];
        };
      };
      services.upower = {
        enable = true;
        criticalPowerAction = "PowerOff";
      };
      services.gvfs.enable = true;
      services.speechd.enable = false;
      security.polkit.extraConfig = lib.mkBefore ''
        polkit.addRule(function (action, subject) {
          if (subject.user == "ian" && action.id.indexOf("org.freedesktop.NetworkManager.") == 0) {
            return polkit.Result.NO;
          }
        });
      '';
      hardware = {
        graphics.enable = true;
        bluetooth.enable = true;
      };
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
      };
      systemd.services.bedtime = {
        description = "Power off for the night";
        serviceConfig.ExecStart = "${config.systemd.package}/bin/systemctl poweroff --check-inhibitors=no";
        startAt = [
          "*-*-* 13:00:00"
          "*-*-* 20:00:00"
        ];
      };
      nix.settings = {
        max-jobs = 0;
        allowed-users = [ "ian" ];
      };
    };
}
