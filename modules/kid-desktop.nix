{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos)
    operator-login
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
      mods = pkgs.symlinkJoin {
        name = "fabulously-optimized-mods";
        paths = [
          "${pack}/mods"
          (pkgs.linkFarm "worldedit" {
            "worldedit-mod-7.4.5.jar" = pkgs.fetchurl {
              url = "https://cdn.modrinth.com/data/1u6JkXh5/versions/6YnCYPwc/worldedit-mod-7.4.5.jar";
              sha512 = "611ff7cc00d78c63a284ef26b6fbc806af295c469375e5e71e4d7e993aa6ea3fa90945e46511c99b6157a01ed5c3868a2a6419b47a38114cc1e67b32c20f7ca3";
            };
          })
        ];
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
        operator-login
        steam
      ];
      services.displayManager = {
        sddm = {
          enable = true;
          wayland.enable = true;
          autoLogin.relogin = true;
        };
        autoLogin = {
          enable = true;
          user = "ian";
        };
        defaultSession = "plasma";
      };
      home-manager.users.ian =
        hm:
        let
          relative = "PrismLauncher/instances/fo";
          instanceDir = "${hm.config.xdg.dataHome}/${relative}";
          game = "${instanceDir}/.minecraft";
        in
        {
          home.stateVersion = config.system.stateVersion;
          xdg.desktopEntries.minecraft = {
            name = "Minecraft";
            exec = "${lib.getExe prism} --launch fo";
            icon = "org.prismlauncher.PrismLauncher";
            categories = [ "Game" ];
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
            "${relative}/.minecraft/mods".source = mods;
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
      services.upower.criticalPowerAction = "PowerOff";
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
