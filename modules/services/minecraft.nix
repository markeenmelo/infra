{ config, inputs, ... }:
let
  inherit (config.fleet) hosts operators;
  root = "/srv/minecraft";
  uid = 375;
  opens = 9;
  closes = 21;
in
{
  flake.modules.nixos.minecraft =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.minecraft-servers;
      inherit (import ../desktop/_minecraft.nix { inherit inputs pkgs; }) pack fo godzilla;
      inherit (import "${inputs.nix-minecraft}/pkgs/all-packages.nix" pkgs) fabricServers;
      units = map (name: "minecraft-server-${name}") (lib.attrNames cfg.servers);
      server = game: {
        enable = true;
        jvmOpts = "-Xmx4G";
        serverProperties = {
          server-port = game.port;
          online-mode = false;
          gamemode = "creative";
          allow-flight = true;
          white-list = false;
        };
      };
    in
    {
      imports = [ "${inputs.nix-minecraft}/modules/minecraft-servers.nix" ];
      nixpkgs.config.allowUnfreePackages = [ "minecraft-server" ];
      users = {
        users.minecraft = { inherit uid; };
        groups.minecraft.gid = uid;
      };
      services.minecraft-servers = {
        enable = true;
        eula = true;
        dataDir = root;
        managementSystem = {
          tmux.enable = false;
          systemd-socket.enable = true;
        };
        servers = {
          creative = lib.mkMerge [
            (server fo)
            {
              package = fabricServers."fabric-${lib.replaceStrings [ "." ] [ "_" ] fo.minecraft}".override {
                loaderVersion = fo.loader;
                jre_headless = fo.java;
              };
              symlinks.mods = pkgs.runCommand "fabric-server-mods" { } ''
                mkdir "$out"
                cp ${pack}/mods/fabric-api-*.jar ${pack}/mods/ForgeConfigAPIPort-*.jar "$out"
                ln -s ${fo.mods}/*.jar "$out"
              '';
            }
          ];
          godzilla = lib.mkMerge [
            (server godzilla)
            {
              package = pkgs.callPackage ../../pkgs/forge-server.nix {
                java = godzilla.java;
                version = "${godzilla.minecraft}-${godzilla.loader}";
                hash = "sha256-3yDSa/uEn0iUcMSJnJa+i4iYrnqMQscjNIjPUaSmMcA=";
              };
              symlinks.mods = godzilla.mods;
            }
          ];
        };
      };
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
        lib.mapAttrsToList (_: conf: conf.serverProperties.server-port)
          cfg.servers;
      systemd = {
        tmpfiles.settings.minecraft.${root}.d = {
          user = "minecraft";
          group = "minecraft";
          mode = "0700";
        };
        services = lib.mkMerge [
          {
            minecraft-layout = {
              description = "Lay out and own the Minecraft dataset once it is mounted";
              requiredBy = map (unit: "${unit}.service") units;
              before = map (unit: "${unit}.service") units;
              unitConfig.RequiresMountsFor = root;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}";
              };
            };
            minecraft-close = {
              description = "Stop the Minecraft servers for the night";
              startAt = "${toString closes}:00";
              serviceConfig = {
                Type = "oneshot";
                ExecStart = "${lib.getExe' config.systemd.package "systemctl"} stop ${toString units}";
              };
            };
          }
          (lib.genAttrs units (_: {
            startAt = "${toString opens}:00";
            unitConfig.RequiresMountsFor = root;
            serviceConfig = {
              ExecCondition = pkgs.writeShellScript "minecraft-open" ''
                printf -v hour '%(%-H)T' -1
                [ "$hour" -ge ${toString opens} ] && [ "$hour" -lt ${toString closes} ]
              '';
              IPAddressDeny = "any";
              IPAddressAllow = map (host: hosts.${host}.tailnetAddress) (operators ++ [ "inspiron" ]);
              ProtectSystem = "strict";
              ReadWritePaths = [ root ];
              NoNewPrivileges = true;
              SystemCallFilter = [
                "@system-service"
                "~@privileged"
              ];
              SystemCallErrorNumber = "EPERM";
            };
          }))
        ];
      };
    };
}
