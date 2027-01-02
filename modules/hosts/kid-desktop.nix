{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.fleet) minecraftPorts;
  inherit (config.flake.modules.nixos)
    gamemode
    operator-login
    pollen
    steam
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
        pollen
        steam
      ];
      fonts = {
        enableDefaultPackages = false;
        packages = [
          pkgs.dejavu_fonts
          pkgs.noto-fonts-color-emoji
        ];
      };
      services.greetd = {
        enable = true;
        settings = {
          default_session.command = "${lib.getExe' pkgs.greetd "agreety"} --cmd ${lib.getExe pkgs.zsh}";
          initial_session = {
            user = "ian";
            command = lib.getExe inputs.pollen.packages.${pkgs.stdenv.hostPlatform.system}.pollen-session;
          };
        };
      };
      home-manager.users.ian = {
        imports = [
          homeManager.minecraft
          homeManager.pollen
        ];
        home.stateVersion = config.system.stateVersion;
        programs.umbriel = {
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
                pollen = args: "spawn pollen-msg ${args}";
                key = args: {
                  action = pollen args;
                  allow_when_locked = true;
                };
              in
              {
                "Mod" = pollen "panel-toggle launcher";
                "Alt+Tab" = "window-switcher-hold";
                "Alt+F4" = {
                  action = "window-close";
                  repeat = false;
                };
                "XF86AudioRaiseVolume" = key "volume-up";
                "XF86AudioLowerVolume" = key "volume-down";
                "XF86AudioMute" = {
                  action = pollen "volume-mute-toggle";
                  allow_when_locked = true;
                  repeat = false;
                };
                "XF86MonBrightnessUp" = key "brightness-up";
                "XF86MonBrightnessDown" = key "brightness-down";
              };
          };
        };
        programs.pollen.settings = {
          idle.behavior = {
            screen-off = {
              enabled = true;
              timeout = 600;
            };
            suspend = {
              timeout = 1800;
              action = "command";
              command = "${lib.getExe' pkgs.procps "pgrep"} -f 'nix-daemon --[s]tdio' >/dev/null || ${lib.getExe' config.systemd.package "systemctl"} suspend";
            };
          };
          lockscreen.lock_before_suspend = false;
          audio.enable_sounds = false;
          plugins.auto_update = "none";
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
          bar = {
            default = {
              margin_ends = "5%";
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
            bottom = {
              position = "bottom";
              thickness = 56;
              scale = 1.75;
              fit_content = true;
              margin_ends = 12;
              start = [ ];
              center = [ "dock" ];
              end = [ ];
            };
          };
          widget.dock.pinned = [
            "brave-origin"
            "steam"
            "minecraft"
            "godzilla"
            "dev.noctalia.luciole"
          ];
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
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
        lib.attrValues minecraftPorts;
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
      nix.settings = {
        max-jobs = 0;
        allowed-users = [ "ian" ];
      };
    };
}
