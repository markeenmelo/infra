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
      ports = lib.mapAttrsToList (_: conf: conf.serverProperties.server-port) cfg.servers;
      units = map (name: "minecraft-server-${name}") (lib.attrNames cfg.servers);
      lazymc =
        assert lib.assertMsg (
          pkgs.lazymc.version == "0.2.11"
        ) "nixpkgs ships lazymc ${pkgs.lazymc.version}: drop the lazymc pin and this override";
        pkgs.lazymc.overrideAttrs {
          src = inputs.lazymc;
          cargoHash = "sha256-7xuO8zcucWfIvC+rDa4dGPfggviCLvbc6gVJbD5CGtU=";
        };
      server = name: game: package: {
        enable = true;
        package = pkgs.writeShellScriptBin "minecraft-server" "exec ${lib.getExe lazymc} --config ${
          (pkgs.formats.toml { }).generate "lazymc.toml" {
            public.address = "${hosts.${config.networking.hostName}.tailnetAddress}:${toString game.port}";
            server = {
              address = "127.0.0.1:${toString game.port}";
              directory = "${root}/${name}";
              command = "${lib.getExe package} -Xmx4G";
              freeze_process = false;
              wake_whitelist = false;
            };
            time.sleep_after = 600;
            advanced.rewrite_server_properties = false;
            config.version = lazymc.version;
          }
        } start";
        jvmOpts = "";
        stopCommand = null;
        serverProperties = {
          server-ip = "127.0.0.1";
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
            (server "creative" fo (
              fabricServers."fabric-${lib.replaceStrings [ "." ] [ "_" ] fo.minecraft}".override {
                loaderVersion = fo.loader;
                jre_headless = fo.java;
              }
            ))
            {
              symlinks.mods = pkgs.runCommand "fabric-server-mods" { } ''
                mkdir "$out"
                cp ${pack}/mods/fabric-api-*.jar ${pack}/mods/ForgeConfigAPIPort-*.jar "$out"
                ln -s ${fo.mods}/*.jar "$out"
              '';
            }
          ];
          godzilla = lib.mkMerge [
            (server "godzilla" godzilla (
              pkgs.callPackage ../../pkgs/forge-server.nix {
                java = godzilla.java;
                version = "${godzilla.minecraft}-${godzilla.loader}";
                hash = "sha256-3yDSa/uEn0iUcMSJnJa+i4iYrnqMQscjNIjPUaSmMcA=";
              }
            ))
            { symlinks.mods = godzilla.mods; }
          ];
        };
      };
      fleet.loopbackGuards.minecraft = {
        inherit ports;
        users = [ "minecraft" ];
      };
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = ports;
      networking.nftables.tables.minecraft = {
        family = "inet";
        content =
          let
            servers = "meta skuid ${toString uid}";
          in
          ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${servers} oifname "lo" ct state established,related accept
              ${servers} oifname "lo" tcp dport { ${lib.concatMapStringsSep ", " toString ports} } accept
              ${servers} oifname "lo" reject
            }
          '';
      };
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
            after = [ "nscd.service" ];
            unitConfig.RequiresMountsFor = root;
            serviceConfig = {
              ExecCondition = pkgs.writeShellScript "minecraft-open" ''
                printf -v hour '%(%-H)T' -1
                [ "$hour" -ge ${toString opens} ] && [ "$hour" -lt ${toString closes} ]
              '';
              IPAddressDeny = "any";
              IPAddressAllow = [
                "localhost"
              ]
              ++ map (host: hosts.${host}.tailnetAddress) (operators ++ [ "inspiron" ]);
              ProtectSystem = "strict";
              ReadWritePaths = [ root ];
              InaccessiblePaths = [
                "-/run/dbus"
                "-/run/nscd"
                "-/run/systemd/resolve"
              ];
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
