{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.flake.modules.nixos) home-manager;
in
{
  flake.modules.nixos.home-manager = {
    imports = [ inputs.home-manager.nixosModules.home-manager ];
    home-manager = {
      backupFileExtension = "backup";
      overwriteBackup = true;
      # shortcut: Home Manager master trails nixpkgs unstable after a branch-off and warns on every evaluation; drop once their versions match again
      sharedModules = [ { home.enableNixpkgsReleaseCheck = false; } ];
      useGlobalPkgs = true;
      useUserPackages = true;
    };
  };

  flake.modules.nixos.desktop =
    { config, pkgs, ... }:
    {
      imports = [ home-manager ];
      home-manager = {
        users.marcos = {
          imports = [
            homeManager.base
            homeManager.desktop
          ];
          home.stateVersion = config.system.stateVersion;
        };
      };
      nixpkgs.config.allowUnfreePackages = [ "spotify" ];
      hardware = {
        firmware = [ pkgs.linux-firmware ];
        bluetooth.enable = true;
      };
      zramSwap.enable = true;
      boot.plymouth.enable = true;
      boot.consoleLogLevel = 3;
      boot.kernelParams = [
        "quiet"
        "udev.log_level=3"
        "systemd.show_status=auto"
      ];
      boot.kernel.sysctl = {
        "vm.swappiness" = 180;
        "vm.page-cluster" = 0;
      };
      networking.networkmanager = {
        enable = true;
        connectionConfig."ipv4.dhcp-send-hostname" = false;
      };
      systemd.user.settings.Manager.DefaultTimeoutStopSec = "10s";
      systemd.services = {
        systemd-logind.restartTriggers = [ config.environment.etc."systemd/logind.conf".source ];
        upower = {
          enableStrictShellChecks = true;
          preStart = "printf 1 > /var/lib/upower/charging-threshold-status";
        };
        "btrfs-scrub@".unitConfig.ConditionACPower = true;
        tailscale-exit-node = {
          description = "Route through the vpn-ca exit node by default";
          wantedBy = [
            "multi-user.target"
            "tailscaled-set.service"
          ];
          after = [ "tailscaled-set.service" ];
          wants = [ "tailscaled-set.service" ];
          path = [
            config.services.tailscale.package
            pkgs.jaq
          ];
          enableStrictShellChecks = true;
          restartIfChanged = false;
          script = ''
            for _ in $(seq 30); do
              if tailscale set --exit-node=vpn-ca; then
                tailscale status --json | jaq -e '.ExitNodeStatus.Online' > /dev/null && exit 0
                echo "tailscale-exit-node: the node named vpn-ca is offline; internet is down until another exit node is picked" >&2
                exit 1
              fi
              sleep 10
            done
            echo "tailscale-exit-node: vpn-ca stayed unreachable for 5 minutes; the exit node is left as it was" >&2
            exit 1
          '';
        };
      };
      services.btrfs.autoScrub.interval = "weekly";
      networking.modemmanager.enable = false;
      security.rtkit.enable = true;
      programs.zsh.enable = true;
      users.users.marcos.shell = pkgs.zsh;
      services = {
        resolved.enable = true;
        tailscale = {
          useRoutingFeatures = "client";
          extraUpFlags = [ "--reset" ];
          extraSetFlags = [
            "--accept-routes"
            "--exit-node-allow-lan-access"
          ];
        };
        pipewire = {
          enable = true;
          alsa.enable = true;
          pulse.enable = true;
          wireplumber.extraConfig.bluez-no-suspend."monitor.bluez.rules" = [
            {
              matches = [ { "node.name" = "~bluez_output.*"; } ];
              actions.update-props."session.suspend-timeout-seconds" = 0;
            }
          ];
        };
        upower = {
          enable = true;
          criticalPowerAction = "PowerOff";
        };
        logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
        gvfs.enable = true;
        power-profiles-daemon.enable = true;
        speechd.enable = false;
      };
      xdg.sounds.enable = false;
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/etc/NetworkManager/system-connections";
          mode = "0700";
        }
        "/var/lib/NetworkManager"
        "/var/lib/bluetooth"
        "/var/lib/upower"
        "/var/lib/power-profiles-daemon"
        "/var/lib/systemd/backlight"
        "/var/lib/systemd/rfkill"
      ];
    };

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      spotifyColors = "${config.xdg.cacheHome}/noctalia/spicetify/noctalia.js";
    in
    {
      imports = [
        inputs.luciole.homeModules.default
        inputs.spicetify-nix.homeManagerModules.default
      ];
      home.packages = lib.filter (lib.meta.availableOn pkgs.stdenv.hostPlatform) [
        pkgs.loupe
        pkgs.papers
        pkgs.telegram-desktop
        pkgs.whatsapp-electron
        (config.programs.spicetify.spicedSpotify.overrideAttrs (old: {
          postInstall = old.postInstall + ''
            extension=$out/share/spotify/Apps/xpui/extensions/noctalia.js
            test -f "$extension"
            ln -sf ${spotifyColors} "$extension"
          '';
        }))
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo-desktop
        pkgs.wl-clipboard
      ];
      programs = {
        luciole.enable = true;
        vesktop = {
          enable = true;
          vencord.settings.enabledThemes = [ "noctalia.css" ];
        };
        noctalia.settings.theme.templates.user.telegram = {
          input_path = "${inputs.noctalia-templates}/telegram/telegram.tdesktop-theme";
          output_path = "$XDG_CONFIG_HOME/telegram-desktop/themes/noctalia.tdesktop-theme";
        };
        noctalia.settings.theme.templates.user.vesktop = {
          input_path = pkgs.writeText "vesktop-noctalia.css" (
            import "${inputs.stylix}/modules/discord/common/color-theme.nix" (
              lib.mapAttrs (_: role: "{{colors.${role}.default.hex_stripped}}") {
                base00 = "surface";
                base01 = "surface_container";
                base02 = "surface_container_high";
                base03 = "outline";
                base04 = "on_surface_variant";
                base05 = "on_surface";
                base06 = "on_surface";
                base07 = "on_background";
                base08 = "error";
                base09 = "tertiary";
                base0A = "secondary";
                base0B = "primary";
                base0C = "tertiary_fixed_dim";
                base0D = "primary_fixed_dim";
                base0E = "secondary_fixed_dim";
                base0F = "secondary_fixed";
              }
            )
          );
          output_path = "$XDG_CONFIG_HOME/vesktop/themes/noctalia.css";
        };
        spicetify.enabledExtensions = [
          {
            src = pkgs.writeTextDir "noctalia.js" "";
            name = "noctalia.js";
          }
        ]
        ++ (with inputs.spicetify-nix.legacyPackages.${pkgs.stdenv.hostPlatform.system}.extensions; [
          keyboardShortcut
          hidePodcasts
          showQueueDuration
          fullAlbumDate
        ]);
        noctalia.settings.theme.templates.user.spicetify = {
          input_path =
            pkgs.runCommand "spicetify-noctalia.js" { nativeBuildInputs = [ pkgs.nodejs ]; }
              ''node --check ${../assets/spicetify-noctalia.js} && cp ${../assets/spicetify-noctalia.js} "$out"'';
          output_path = spotifyColors;
        };
      };
      xdg = {
        enable = true;
        userDirs = {
          enable = true;
          createDirectories = true;
        };
      };
    };
}
