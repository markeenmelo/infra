{
  flake.modules.nixos.fan2go =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      yaml = pkgs.formats.yaml { };
      settings = yaml.generate "fan2go.yaml" config.fleet.fan2go;
      channels = lib.concatMapStringsSep " " (
        fan: "${fan.hwmon.platform}:${toString fan.hwmon.pwmChannel}"
      ) config.fleet.fan2go.fans;
      modes = "/run/fan2go-modes";
      eachChannel =
        name: body:
        pkgs.writeShellScript name ''
          mkdir -p ${modes}
          for ch in ${channels}; do
            for n in /sys/class/hwmon/hwmon*/name; do
              read -r chip < "$n"
              [ "$chip" = "''${ch%:*}" ] || continue
              f="''${n%/name}/pwm''${ch#*:}_enable"
              ${body}
            done
          done
          exit 0
        '';
    in
    {
      options.fleet.fan2go = lib.mkOption {
        inherit (yaml) type;
        description = "The host's fan2go sensors, curves and fans, in fan2go's YAML schema, each fan's hwmon platform the chip's exact hwmon name; the database path is the module's.";
      };
      config = {
        fleet.fan2go.dbPath = "/var/lib/fan2go/fan2go.db";
        systemd.services.fan2go = {
          description = "fan2go with ${config.networking.hostName}'s fan curve";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          serviceConfig = {
            ExecStartPre = eachChannel "fan2go-save-modes" ''[ -e "${modes}/$ch" ] || { read -r m < "$f"; [ "$m" -ge 2 ] && read -r p < "''${f%_enable}" && echo "$m $p" > "${modes}/$ch"; }'';
            ExecStart = "${lib.getExe pkgs.fan2go} -c ${settings} --no-style";
            ExecStopPost = eachChannel "fan2go-restore-modes" ''[ -r "${modes}/$ch" ] && read -r m p < "${modes}/$ch" && { [ -z "$p" ] || { echo 1 > "$f" && echo "$p" > "''${f%_enable}"; }; echo "$m" > "$f"; }'';
            Restart = "always";
            RestartSec = 10;
            StateDirectory = "fan2go";
          };
        };
        preservation.preserveAt."/persist".directories = [ "/var/lib/fan2go" ];
      };
    };
}
