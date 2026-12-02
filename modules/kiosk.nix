{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos)
    home-manager
    operator-login
    steam
    ;
  gameMode =
    { lib, ... }:
    {
      imports = [ "${inputs.jovian}/modules" ];
      jovian.steam.enable = true;
      services.orca.enable = false;
      security.wrappers.galileo-mura-extractor.enable = false;
      security.polkit.extraConfig = lib.mkBefore ''
        polkit.addRule(function (action, subject) {
          if (action.id.indexOf("org.valve.policykit.") == 0) {
            return polkit.Result.NO;
          }
        });
      '';
      services.upower.criticalPowerAction = lib.mkForce "PowerOff";
      systemd.user.services.gamescope-session = {
        overrideStrategy = "asDropin";
        wants = [ "steam-config-patcher.service" ];
        after = [ "steam-config-patcher.service" ];
      };
      nixpkgs.config.allowUnfreePackages = [
        "steam-jupiter-unwrapped"
        "steamdeck-hw-theme"
      ];
    };
  steamConfig =
    { lib, ... }:
    {
      imports = [ inputs.steam-config-nix.homeModules.default ];
      programs.steam.config = {
        enable = true;
        onSteamRunning = "skip";
      };
      systemd.user.services.steam-config-patcher.Service = {
        Type = lib.mkForce "oneshot";
        TimeoutStartSec = "1min";
      };
    };
in
{
  flake.modules.nixos.kiosk =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      java = pkgs.graalvmPackages.graalvm-ce;
      prism = pkgs.prismlauncher.override { jdks = [ java ]; };
      pack = pkgs.callPackage "${inputs.nix-minecraft}/pkgs/tools/fetchModrinthModpack" { } {
        pname = "fabulously-optimized";
        version = "14.1.2";
        url = "https://cdn.modrinth.com/data/1KVo5zza/versions/OuZrT7BT/Fabulously.Optimized-v14.1.2.mrpack";
        side = "client";
        packHash = "sha256-R/x2dCdlT9XjmR9EY4Eb1fXSOALg5TVwhdNAvW/OkME=";
        postInstall = "rm $out/mods/e4mc*";
      };
      memory = ''
        MinMemAlloc=4096
        MaxMemAlloc=6144
      '';
      launcher = pkgs.writeText "prismlauncher.cfg" ''
        [General]
        Language=en_US
        ApplicationTheme=system
        JavaPath=${java}/bin/java
        ${memory}
      '';
      instance = pkgs.writeText "instance.cfg" ''
        [General]
        InstanceType=OneSix
        name=Fabulously Optimized
        OverrideJavaLocation=true
        JavaPath=${java}/bin/java
        OverrideMemory=true
        ${memory}
        OverrideJavaArgs=true
        JvmArgs=-XX:+UseZGC -XX:+AlwaysPreTouch -XX:+UseTransparentHugePages -XX:+UseStringDeduplication
        OverrideNativeWorkarounds=true
        UseNativeOpenAL=true
        OverridePerformance=true
        EnableFeralGamemode=true
      '';
      components = pkgs.writeText "mmc-pack.json" (
        builtins.toJSON {
          formatVersion = 1;
          components = [
            {
              uid = "net.minecraft";
              version = "26.2";
              important = true;
            }
            {
              uid = "net.fabricmc.fabric-loader";
              version = "0.20.1";
            }
          ];
        }
      );
    in
    {
      imports = [
        gameMode
        home-manager
        operator-login
        steam
      ];
      jovian.steam = {
        autoStart = true;
        user = "ian";
        desktopSession = "plasma";
      };
      home-manager.users.ian = {
        imports = [ steamConfig ];
        home.stateVersion = config.system.stateVersion;
        programs.steam.config.nonSteamApps.Minecraft = {
          target = prism;
          args = [
            "--launch"
            "fo"
          ];
        };
      };
      users.users.ian = {
        isNormalUser = true;
        uid = 1001;
        description = "Ian";
        extraGroups = [
          "audio"
          "video"
          "input"
          "gamemode"
        ];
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
      ];
      systemd.services.minecraft-instance = {
        description = "Lay the declared Minecraft instance into Ian's Prism Launcher";
        wantedBy = [
          "multi-user.target"
          "display-manager.service"
        ];
        before = [ "display-manager.service" ];
        path = [ pkgs.crudini ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "ian";
        };
        script = ''
          data=$HOME/.local/share/PrismLauncher
          game=$data/instances/fo/.minecraft
          mkdir -p "$game"
          own() {
            touch "$2"
            crudini --ini-options=nospace --merge "$2" < "$1"
          }
          own ${launcher} "$data/prismlauncher.cfg"
          own ${instance} "$data/instances/fo/instance.cfg"
          install -m 644 ${components} "$data/instances/fo/mmc-pack.json"
          [ -e "$game/config" ] || { cp -r ${pack}/config "$game/config"; chmod -R u+w "$game/config"; }
          ln -sfnT ${pack}/mods "$game/mods"
          ln -sfnT ${pack}/resourcepacks "$game/resourcepacks"
        '';
      };
      programs.gamemode.enable = true;
      services.desktopManager.plasma6.enable = true;
      environment.plasma6.excludePackages = with pkgs.kdePackages; [
        ark
        discover
        elisa
        gwenview
        kate
        khelpcenter
        konsole
        krdp
        ktexteditor
        okular
        plasma-browser-integration
        spectacle
      ];
      programs.brave = {
        enable = true;
        package = pkgs.brave-origin;
        policies = {
          DnsOverHttpsMode = "off";
          TorDisabled = true;
          BraveVPNDisabled = true;
        };
      };
      services.power-profiles-daemon.enable = false;
      environment.etc."xdg/kdeglobals".text = ''
        [KDE Action Restrictions][$i]
        action/lock_screen=false
      '';
      environment.etc."xdg/kscreenlockerrc".text = ''
        [Daemon][$i]
        Autolock=false
        LockOnResume=false
      '';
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
      powerManagement.cpuFreqGovernor = "performance";
      systemd.services.bedtime = {
        description = "Power off for the night";
        serviceConfig.ExecStart = "${config.systemd.package}/bin/systemctl poweroff";
        startAt = [
          "*-*-* 13:00:00"
          "*-*-* 20:00:00"
        ];
      };
      nix = {
        settings = {
          max-jobs = 0;
          allowed-users = [ "ian" ];
        };
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 14d";
        };
      };
    };
}
