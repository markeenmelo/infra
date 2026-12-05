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
      memory = {
        MinMemAlloc = 4096;
        MaxMemAlloc = 6144;
      };
      instance = pkgs.writeText "instance.cfg" ''
        [General]
        InstanceType=OneSix
        name=Fabulously Optimized
        OverrideJavaLocation=true
        JavaPath=${java}/bin/java
        OverrideMemory=true
        ${lib.generators.toKeyValue { } memory}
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
      home-manager.users.ian =
        hm:
        let
          relative = "PrismLauncher/instances/fo";
          instanceDir = "${hm.config.xdg.dataHome}/${relative}";
          game = "${instanceDir}/.minecraft";
        in
        {
          imports = [ steamConfig ];
          home.stateVersion = config.system.stateVersion;
          programs.steam.config.nonSteamApps.Minecraft = {
            target = prism;
            args = [
              "--launch"
              "fo"
            ];
          };
          programs.prismlauncher = {
            enable = true;
            package = prism;
            settings = {
              Language = "en_US";
              ApplicationTheme = "system";
              JavaPath = "${java}/bin/java";
              inherit (memory) MinMemAlloc MaxMemAlloc;
            };
          };
          xdg.dataFile = {
            "${relative}/.minecraft/mods".source = "${pack}/mods";
            "${relative}/.minecraft/resourcepacks".source = "${pack}/resourcepacks";
          };
          home.activation.minecraftInstance =
            hm.lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
              ''
                mkdir -p ${game}
                touch ${instanceDir}/instance.cfg
                ${lib.getExe pkgs.crudini} --ini-options=nospace --merge ${instanceDir}/instance.cfg < ${instance}
                install -m 644 ${components} ${instanceDir}/mmc-pack.json
                [ -e ${game}/config ] || { cp -r ${pack}/config ${game}/config; chmod -R u+w ${game}/config; }
              '';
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
      nix.settings = {
        max-jobs = 0;
        allowed-users = [ "ian" ];
      };
    };
}
