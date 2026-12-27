{ config, inputs, ... }:
let
  inherit (config.fleet.hosts) bastion;
in
{
  flake.modules.homeManager.minecraft =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      minecraft = import ./_minecraft.nix { inherit inputs pkgs; };
      inherit (minecraft) pack;
      prism = pkgs.prismlauncher.override {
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
          inherit (minecraft.fo) java minecraft port;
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
            port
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
      relative = id: "PrismLauncher/instances/${id}";
      instanceDir = id: "${config.xdg.dataHome}/${relative id}";
      game = "${instanceDir "fo"}/.minecraft";
    in
    {
      programs.prismlauncher = {
        enable = true;
        package = prism;
        settings = {
          Language = "en_US";
          ApplicationTheme = "system";
          JavaPath = "${minecraft.fo.java}/bin/java";
          inherit (memory) MinMemAlloc MaxMemAlloc;
        };
      };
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
            "${lib.toLower instance.title}-online" = lib.mkMerge [
              entry
              {
                name = "${instance.title} Online";
                exec = "${launch} --server ${bastion.tailnetAddress}:${toString instance.port}";
              }
            ];
          }
        ) instances
      );
      xdg.dataFile = lib.mkMerge [
        (lib.mapAttrs' (
          id: instance: lib.nameValuePair "${relative id}/.minecraft/mods" { source = instance.mods; }
        ) instances)
        { "${relative "fo"}/.minecraft/resourcepacks".source = "${pack}/resourcepacks"; }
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
              [ -e ${game}/config ] || { cp -r ${pack}/config ${game}/config; chmod -R u+w ${game}/config; }
            ''
          );
    };
}
