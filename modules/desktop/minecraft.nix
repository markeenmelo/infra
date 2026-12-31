{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) hosts minecraftPorts operators;
in
{
  options.fleet.minecraftPorts = lib.mkOption {
    type = lib.types.attrsOf lib.types.port;
    description = "Port each OffPrism instance opens its worlds on: inspiron admits them on the tailnet and the `tofu` app hands them to `opentofu/tailscale`, which lets only the operator's workstations use them.";
  };
  config.fleet.minecraftPorts = {
    fo = 25565;
    godzilla = 25566;
  };

  config.flake.modules.homeManager.minecraft =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      minecraft = import ./_minecraft.nix { inherit inputs pkgs; };
      inherit (minecraft) pack;
      prism = pkgs.prismlauncher.override {
        prismlauncher-unwrapped = pkgs.prismlauncher-unwrapped.overrideAttrs {
          inherit ((lib.importJSON ../../.tack/pins.lock.json).offprism) version;
          src = inputs.offprism;
          # shortcut: upstream sets -Werror and GCC 16 warns falsely in RPCSink.h, drop this once OffPrism stops setting -Werror, as Prism 12.0.0 did
          env.NIX_CFLAGS_COMPILE = "-Wno-error";
          postInstall = "ln -s offprism $out/bin/prismlauncher";
        };
        jdks = [
          minecraft.fo.java
          minecraft.godzilla.java
        ];
      };
      memory = {
        MinMemAlloc = 4096;
        MaxMemAlloc = 6144;
      };
      instances = {
        fo = {
          inherit (minecraft.fo) java minecraft;
          name = "Fabulously Optimized";
          title = "Minecraft";
          icon =
            pkgs.runCommand "minecraft.svg" { }
              "cp ${pkgs.papirus-icon-theme}/share/icons/Papirus/64x64/apps/minecraft.svg $out";
          mods = pkgs.symlinkJoin {
            name = "fabulously-optimized-mods";
            paths = [
              "${pack}/mods"
              minecraft.fo.mods
              (pkgs.linkFarm "open-to-lan" {
                "open-to-lan.jar" = pkgs.callPackage ../../pkgs/open-to-lan.nix {
                  inherit (minecraft.fo) loader minecraft;
                  fabricApi = "${pack}/mods/fabric-api-*.jar";
                  port = minecraftPorts.fo;
                };
              })
            ];
          };
          jvmArgs = "-XX:+UseZGC -XX:+AlwaysPreTouch -XX:+UseTransparentHugePages -XX:+UseStringDeduplication";
          loader = {
            uid = "net.fabricmc.fabric-loader";
            version = minecraft.fo.loader;
          };
        };
        godzilla = {
          inherit (minecraft.godzilla)
            java
            minecraft
            mods
            ;
          name = "Godzilla";
          title = "Godzilla";
          icon =
            pkgs.runCommand "godzilla.png" { }
              "${lib.getExe pkgs.unzip} -p ${inputs.greborn} logo.png > $out";
          jvmArgs = "";
          loader = {
            uid = "net.minecraftforge";
            version = minecraft.godzilla.loader;
          };
        };
      };
      settings =
        instance:
        pkgs.writeText "instance.cfg" ''
          [General]
          InstanceType=OneSix
          name=${instance.name}
          OverrideJavaLocation=true
          JavaPath=${instance.java}/bin/java
          OverrideMemory=true
          ${lib.generators.toKeyValue { } memory}
          OverrideJavaArgs=true
          JvmArgs=${instance.jvmArgs}
          OverrideNativeWorkarounds=true
          UseNativeOpenAL=true
          OverridePerformance=true
          EnableFeralGamemode=true
        '';
      launcherSettings = pkgs.writeText "offprism.cfg" ''
        [General]
        Language=en_US
        ApplicationTheme=system
        JavaPath=${minecraft.fo.java}/bin/java
        ${lib.generators.toKeyValue { } memory}
      '';
      components =
        instance:
        pkgs.writeText "mmc-pack.json" (
          builtins.toJSON {
            formatVersion = 1;
            components = [
              {
                uid = "net.minecraft";
                version = instance.minecraft;
                important = true;
              }
              instance.loader
            ];
          }
        );
      relative = id: "OffPrism/instances/${id}";
      instanceDir = id: "${config.xdg.dataHome}/${relative id}";
      game = "${instanceDir "fo"}/.minecraft";
    in
    {
      home.packages = [ prism ];
      xdg.desktopEntries = lib.mkMerge (
        lib.mapAttrsToList (
          id: instance:
          let
            entry = {
              icon = "${instance.icon}";
              categories = [ "Game" ];
            };
            launch = "${lib.getExe prism} --launch ${id}";
          in
          {
            ${lib.toLower instance.title} = lib.mkMerge [
              entry
              {
                name = instance.title;
                exec = launch;
              }
            ];
            "${lib.toLower instance.title}-online" =
              lib.mkIf (lib.elem osConfig.networking.hostName operators)
                (
                  lib.mkMerge [
                    entry
                    {
                      name = "${instance.title} Online";
                      exec = "${launch} --server ${hosts.inspiron.tailnetAddress}:${toString minecraftPorts.${id}}";
                    }
                  ]
                );
          }
        ) instances
      );
      xdg.dataFile = lib.mkMerge [
        (lib.mapAttrs' (
          id: instance: lib.nameValuePair "${relative id}/.minecraft/mods" { source = instance.mods; }
        ) instances)
        {
          "${relative "fo"}/.minecraft/resourcepacks".source = "${pack}/resourcepacks";
          "${relative "godzilla"}/.minecraft/kubejs/client_scripts/open-to-lan.js".text = ''
            ClientEvents.loggedIn(() => {
              const world = Client.getSingleplayerServer()
              if (!world) return
              world.setUsesAuthentication(false)
              world.publishServer(world.getDefaultGameType(), true, ${toString minecraftPorts.godzilla})
            })
          '';
        }
      ];
      home.activation.minecraftInstance =
        lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
          (
            lib.concatStrings (
              lib.mapAttrsToList (id: instance: ''
                mkdir -p ${instanceDir id}/.minecraft
                touch ${instanceDir id}/instance.cfg
                ${lib.getExe pkgs.crudini} --ini-options=nospace --merge ${instanceDir id}/instance.cfg < ${settings instance}
                install -m 644 ${components instance} ${instanceDir id}/mmc-pack.json
              '') instances
            )
            + ''
              touch ${config.xdg.dataHome}/OffPrism/offprism.cfg
              ${lib.getExe pkgs.crudini} --ini-options=nospace --merge ${config.xdg.dataHome}/OffPrism/offprism.cfg < ${launcherSettings}
              [ -e ${game}/config ] || { cp -r ${pack}/config ${game}/config; chmod -R u+w ${game}/config; }
            ''
          );
    };
}
