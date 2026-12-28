{ config, lib, ... }:
let
  inherit (config.fleet.night) closes opens;
in
{
  options.fleet.night = {
    closes = lib.mkOption {
      type = lib.types.ints.between 0 19;
      description = "Hour, in Toronto time, at which the edge closes; the `Public endpoint down` alert reads it too.";
    };
    opens = lib.mkOption {
      type = lib.types.ints.between 1 19;
      description = "Hour, in Toronto time and after `closes`, at which the edge opens again.";
    };
  };
  config.fleet.night = {
    closes = 1;
    opens = 8;
  };

  config.flake.modules.nixos.night =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      units = [
        "livekit"
        "nginx"
      ];
    in
    {
      systemd.services = lib.mkMerge [
        {
          night-close = {
            description = "Stop what the internet reaches for the night";
            startAt = "${toString closes}:00";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${lib.getExe' config.systemd.package "systemctl"} stop ${
                lib.concatMapStringsSep " " (unit: "${unit}.service") units
              }";
            };
          };
        }
        {
          livekit.serviceConfig.ExecStop = pkgs.writeShellScript "livekit-force-stop" ''
            kill "$MAINPID"
            sleep 1
          '';
        }
        (lib.genAttrs units (_: {
          startAt = "${toString opens}:00";
          serviceConfig.ExecCondition = pkgs.writeShellScript "edge-open" ''
            printf -v hour '%(%-H)T' -1
            [ "$hour" -lt ${toString closes} ] || [ "$hour" -ge ${toString opens} ]
          '';
        }))
      ];
    };
}
